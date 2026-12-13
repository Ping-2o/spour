#import "Shared/Ambient/SGAmbientLibrary.h"
#import "Shared/Ambient/SGAmbient.h"
#import "Core/SGCore.h"
#import <CommonCrypto/CommonDigest.h>
#import <Network/Network.h>

// Where the catalog and its files live. The catalog is one JSON document naming the scenes, the
// sounds and every file with its size, frame count and SHA-256; the files sit beside it, ciphered,
// under the key the same document gives.
static NSString *const SGAmbientCatalogURL = @"https://spoti.pw/Ambient/catalog.json";
static NSString *const SGAmbientFilesURL = @"https://spoti.pw/Ambient/";
static NSString *const SGAmbientKeysURL = @"https://spoti.pw/Ambient/keys.json";
static const NSTimeInterval SGAmbientCatalogFresh = 6 * 60 * 60;
static const NSInteger SGAmbientMaxRunning = 2;

static NSData *DataOf(id value) {
    if ([value isKindOfClass:NSData.class]) return value;
    if ([value isKindOfClass:NSString.class]) return [[NSData alloc] initWithBase64EncodedString:value options:0];
    return nil;
}

// The catalog's keys, by file name. The library keeps them; a stream asks here while it opens.
NSData *SGAmbientKeyForFile(NSString *name) {
    return DataOf([[SGAmbientLibrary shared] keyForName:name][@"key"]);
}
NSData *SGAmbientIVForFile(NSString *name) {
    return DataOf([[SGAmbientLibrary shared] keyForName:name][@"iv"]);
}

#pragma mark - a job

@implementation SGAmbientJob
@end

#pragma mark - the library

@implementation SGAmbientLibrary {
    NSLock *_lock;
    NSMutableDictionary<NSString *, NSDictionary *> *_keys;
    BOOL _keysLoaded;
    double _keysTried;
    NSMutableDictionary<NSString *, SGAmbientFile *> *_onDisk;
    NSMutableDictionary<NSString *, SGAmbientJob *> *_jobs;
    NSMutableArray<SGAmbientJob *> *_order;
    dispatch_queue_t _io;
    NSOperationQueue *_netQueue;
    NSURLSession *_session;
    nw_path_monitor_t _monitor;
    BOOL _unmetered;
    BOOL _progressPending;
    BOOL _fetching;
    BOOL _dev;
    BOOL _pumping;
    BOOL _pumpAgain;
    BOOL _refetch;
    BOOL _soonScheduled;
    double _lastAttempt;
    double _lastSuccess;
    double _pausedUntil;
    BOOL _plusAtFetch;
    unsigned long long _sessionAtFetch;
    NSString *_catalogProblem;
    NSString *_downloadProblem;
    NSMutableDictionary *_orphanOwners;
    NSMutableOrderedSet *_afterRefresh;
    NSMutableSet *_refreshed;
    NSArray<SGAmbientCatalogSound *> *_sounds;
    NSArray<SGAmbientCatalogScene *> *_scenes;
}

+ (instancetype)shared {
    static SGAmbientLibrary *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _lock = [NSLock new];
    _keys = [NSMutableDictionary dictionary];
    _onDisk = [NSMutableDictionary dictionary];
    _jobs = [NSMutableDictionary dictionary];
    _order = [NSMutableArray array];
    _orphanOwners = [NSMutableDictionary dictionary];
    _afterRefresh = [NSMutableOrderedSet orderedSet];
    _refreshed = [NSMutableSet set];
    _io = dispatch_queue_create("pw.spoti.ambient.io", DISPATCH_QUEUE_SERIAL);
    _netQueue = [NSOperationQueue new];
    _netQueue.maxConcurrentOperationCount = 4;
    _sounds = @[];
    _scenes = @[];
    _unmetered = YES;
    [self loadCache];
    [self watchNetwork];
    return self;
}

static NSString *directory(void) {
    static NSString *directory;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject;
        directory = [caches stringByAppendingPathComponent:@"Ambient"];
        [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    });
    return directory;
}

static double now(void) { return NSDate.date.timeIntervalSince1970; }

- (void)onMain:(dispatch_block_t)block {
    if (!block) return;
    if (NSThread.isMainThread) block();
    else dispatch_async(dispatch_get_main_queue(), block);
}

- (void)notify {
    [self onMain:^{
        [NSNotificationCenter.defaultCenter postNotificationName:SGAmbientLibraryDidChangeNotification object:nil];
    }];
}

- (void)notifyProgress {
    @synchronized (self) {
        if (_progressPending) return;
        _progressPending = YES;
    }
    [self onMain:^{
        @synchronized (self) { _progressPending = NO; }
        [NSNotificationCenter.defaultCenter postNotificationName:SGAmbientLibraryDidChangeNotification object:nil];
    }];
}

- (NSString *)problem {
    @synchronized (self) { return _catalogProblem ?: _downloadProblem; }
}
- (NSArray<SGAmbientCatalogSound *> *)sounds {
    @synchronized (self) { return _sounds; }
}
- (void)setSounds:(NSArray<SGAmbientCatalogSound *> *)sounds {
    @synchronized (self) { _sounds = sounds; }
}
- (NSArray<SGAmbientCatalogScene *> *)scenes {
    @synchronized (self) { return _scenes; }
}
- (void)setScenes:(NSArray<SGAmbientCatalogScene *> *)scenes {
    @synchronized (self) { _scenes = scenes; }
}

#pragma mark keys

- (NSDictionary *)keyForName:(NSString *)name {
    if (!name.length) return nil;
    [self loadKeysIfNeeded];
    @synchronized (self) { return _keys[name]; }
}

- (void)loadKeysIfNeeded {
    @synchronized (self) {
        if (_keysLoaded) return;
        // A failed read is retried later rather than remembered as loaded: the keys may land after
        // the first sound asks for them.
        if (_keysTried && now() - _keysTried < 60) return;
        _keysTried = now();
        NSString *path = [directory() stringByAppendingPathComponent:@"keys.json"];
        NSData *data = [NSData dataWithContentsOfFile:path];
        id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        if (![parsed isKindOfClass:NSDictionary.class]) return;
        NSDictionary *files = parsed[@"files"] ?: parsed;
        for (NSString *name in files) {
            if ([files[name] isKindOfClass:NSDictionary.class]) _keys[name] = files[name];
        }
        _keysLoaded = YES;
    }
}

#pragma mark disk

- (void)scanDisk {
    for (SGAmbientFile *file in [self everyFile]) {
        file.devPath = [directory() stringByAppendingPathComponent:file.name];
    }
}

- (void)loadCache {
    NSString *catalogPath = [directory() stringByAppendingPathComponent:@"catalog.json"];
    NSData *catalog = [NSData dataWithContentsOfFile:catalogPath];
    if (!catalog) return;
    NSString *keysPath = [directory() stringByAppendingPathComponent:@"keys.json"];
    NSData *keys = [NSData dataWithContentsOfFile:keysPath];
    [self applyCatalog:catalog keys:keys raw:nil];
}

- (NSArray<SGAmbientFile *> *)everyFile {
    NSMutableArray *all = [NSMutableArray array];
    NSArray *sounds = nil, *scenes = nil;
    @synchronized (self) { sounds = _sounds; scenes = _scenes; }
    for (SGAmbientCatalogSound *sound in sounds) [all addObjectsFromArray:sound.files];
    for (SGAmbientCatalogScene *scene in scenes) if (scene.plate && ![all containsObject:scene.plate]) [all addObject:scene.plate];
    @synchronized (self) {
        for (SGAmbientFile *file in _onDisk.allValues) if (![all containsObject:file]) [all addObject:file];
    }
    return all;
}

- (BOOL)isUnlocked:(SGAmbientFile *)file { return file.unlocked; }
- (BOOL)isDownloaded:(SGAmbientFile *)file { return file.downloaded; }

- (SGAmbientCatalogSound *)soundWithID:(NSString *)identifier {
    NSArray *sounds = nil;
    @synchronized (self) { sounds = _sounds; }
    for (SGAmbientCatalogSound *sound in sounds) if ([sound.identifier isEqualToString:identifier]) return sound;
    return nil;
}

- (SGAmbientCatalogScene *)sceneWithID:(NSString *)identifier {
    NSArray *scenes = nil;
    @synchronized (self) { scenes = _scenes; }
    for (SGAmbientCatalogScene *scene in scenes) if ([scene.identifier isEqualToString:identifier]) return scene;
    return nil;
}

- (NSArray<SGAmbientFile *> *)filesOfSound:(SGAmbientCatalogSound *)sound { return sound ? sound.files : @[]; }

- (NSArray<SGAmbientFile *> *)filesOfScene:(SGAmbientCatalogScene *)scene {
    if (!scene) return @[];
    NSMutableArray *files = [NSMutableArray array];
    if (scene.plate) [files addObject:scene.plate];
    for (NSString *soundID in scene.volumes) {
        SGAmbientCatalogSound *sound = [self soundWithID:soundID];
        for (SGAmbientFile *file in sound.files) if (![files containsObject:file]) [files addObject:file];
    }
    return files;
}

- (BOOL)allReady:(NSArray<SGAmbientFile *> *)files {
    if (!files.count) return NO;
    for (SGAmbientFile *file in files) if (!file.downloaded) return NO;
    return YES;
}
- (BOOL)sceneReady:(SGAmbientCatalogScene *)scene { return [self allReady:[self filesOfScene:scene]]; }
- (BOOL)soundReady:(SGAmbientCatalogSound *)sound { return [self allReady:[self filesOfSound:sound]]; }

- (unsigned long long)sizeOfFiles:(NSArray<SGAmbientFile *> *)files {
    unsigned long long size = 0;
    for (SGAmbientFile *file in files) size += file.size;
    return size;
}
- (unsigned long long)sizeOfScene:(SGAmbientCatalogScene *)scene { return [self sizeOfFiles:[self filesOfScene:scene]]; }
- (unsigned long long)sizeOfSound:(SGAmbientCatalogSound *)sound { return [self sizeOfFiles:[self filesOfSound:sound]]; }

- (unsigned long long)bytesOnDisk {
    unsigned long long bytes = 0;
    for (SGAmbientFile *file in [self everyFile]) {
        NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:file.devPath error:nil];
        bytes += [attributes[NSFileSize] unsignedLongLongValue];
    }
    return bytes;
}

- (float)progressOf:(NSArray<SGAmbientFile *> *)files {
    if (!files.count) return 0;
    double done = 0;
    @synchronized (self) {
        for (SGAmbientFile *file in files) {
            if (file.downloaded) { done += 1; continue; }
            SGAmbientJob *job = _jobs[file.name];
            if (job && file.size) done += MIN(1, (double)job.received / file.size);
        }
    }
    return (float)(done / files.count);
}
- (float)progressForScene:(SGAmbientCatalogScene *)scene { return [self progressOf:[self filesOfScene:scene]]; }
- (float)progressForSound:(SGAmbientCatalogSound *)sound { return [self progressOf:[self filesOfSound:sound]]; }

#pragma mark catalog

- (void)refreshIfStale {
    BOOL fetch = NO;
    @synchronized (self) {
        if (_fetching) return;
        fetch = !_lastSuccess || now() - _lastSuccess > SGAmbientCatalogFresh;
    }
    if (fetch) [self refresh];
}

- (void)refresh {
    @synchronized (self) {
        if (_fetching) { _refetch = YES; return; }
        _fetching = YES;
        _lastAttempt = now();
    }
    [self fetch];
}

- (void)refreshSoon {
    if (_soonScheduled) return;
    _soonScheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self->_soonScheduled = NO;
        [self refresh];
    });
}

- (void)retryAfterRefresh:(double)seconds { @synchronized (self) { _pausedUntil = now() + seconds; } }

- (void)fetch {
    NSURL *url = [NSURL URLWithString:SGAmbientCatalogURL];
    NSURLSessionDataTask *task = [[self session] dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (error || status >= 400 || !data) {
            [self fetchFailed:error ? @"Offline" : [self problemForStatus:status]];
            return;
        }
        // The keys come beside the catalog; a build that carries them in it needs no second ask.
        NSURLSessionDataTask *keysTask = [[self session] dataTaskWithURL:[NSURL URLWithString:SGAmbientKeysURL] completionHandler:^(NSData *keys, NSURLResponse *keysResponse, NSError *keysError) {
            [self applyCatalog:data keys:keysError ? nil : keys raw:nil];
        }];
        [keysTask resume];
    }];
    [task resume];
}

- (NSString *)problemForStatus:(NSInteger)status {
    if (status == 401) return @"Sign in required";
    if (status == 402) return @"Plus required";
    if (status == 403) return @"Not available for this account";
    if (status == 404) return @"Not available yet";
    if (status == 429 || status >= 500) return @"Try again later";
    return @"Offline";
}

- (void)applyCatalog:(NSData *)catalog keys:(NSData *)keys raw:(id)raw {
    id root = raw ?: [NSJSONSerialization JSONObjectWithData:catalog options:0 error:nil];
    if (![root isKindOfClass:NSDictionary.class]) {
        [self fetchFailed:@"Try again later"];
        return;
    }
    NSDictionary *document = root;
    NSArray *fileList = document[@"files"];
    NSMutableDictionary<NSString *, SGAmbientFile *> *files = [NSMutableDictionary dictionary];

    if ([fileList isKindOfClass:NSArray.class]) {
        for (NSDictionary *entry in fileList) {
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            SGAmbientFile *file = [SGAmbientFile new];
            file.name = entry[@"name"];
            file.size = [entry[@"size"] unsignedLongLongValue];
            file.frames = [entry[@"frames"] unsignedLongLongValue];
            file.sha256 = entry[@"sha256"];
            file.plus = [entry[@"plus"] boolValue];
            file.devPath = [directory() stringByAppendingPathComponent:file.name];
            if (file.name.length) files[file.name] = file;
        }
    }

    NSMutableArray<SGAmbientCatalogSound *> *sounds = [NSMutableArray array];
    for (NSDictionary *entry in document[@"sounds"]) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        SGAmbientCatalogSound *sound = [SGAmbientCatalogSound new];
        sound.identifier = entry[@"id"];
        sound.name = entry[@"name"] ?: sound.identifier;
        sound.plus = [entry[@"plus"] boolValue];
        sound.generated = [entry[@"generated"] boolValue];
        sound.gain = [entry[@"gain"] floatValue] ?: 1;
        sound.eventRate = [entry[@"eventRate"] floatValue];
        sound.bed = files[entry[@"bed"] ?: @""];
        sound.frames = [entry[@"frames"] unsignedLongLongValue];
        NSMutableArray *events = [NSMutableArray array];
        for (NSDictionary *event in entry[@"events"]) {
            if (![event isKindOfClass:NSDictionary.class]) continue;
            SGAmbientFile *file = files[event[@"file"] ?: @""];
            if (!file) continue;
            [events addObject:@{@"file": file, @"at": event[@"at"] ?: @0, @"gain": event[@"gain"] ?: @1}];
        }
        sound.events = events;
        if (sound.identifier.length) [sounds addObject:sound];
    }

    NSMutableArray<SGAmbientCatalogScene *> *scenes = [NSMutableArray array];
    for (NSDictionary *entry in document[@"scenes"]) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        SGAmbientCatalogScene *scene = [SGAmbientCatalogScene new];
        scene.identifier = entry[@"id"];
        scene.name = entry[@"name"] ?: scene.identifier;
        scene.glyph = entry[@"glyph"];
        scene.line = entry[@"line"];
        scene.plus = [entry[@"plus"] boolValue];
        scene.plate = files[entry[@"plate"] ?: @""];
        NSMutableDictionary *volumes = [NSMutableDictionary dictionary];
        [entry[@"volumes"] enumerateKeysAndObjectsUsingBlock:^(NSString *sound, NSNumber *volume, BOOL *stop) {
            if ([volume isKindOfClass:NSNumber.class]) volumes[sound] = volume;
        }];
        scene.volumes = volumes;
        if (scene.identifier.length) [scenes addObject:scene];
    }

    id keysRoot = keys ? [NSJSONSerialization JSONObjectWithData:keys options:0 error:nil] : document[@"keys"];
    if ([keysRoot isKindOfClass:NSDictionary.class]) {
        NSDictionary *keyFiles = keysRoot[@"files"] ?: keysRoot;
        @synchronized (self) {
            for (NSString *name in keyFiles) {
                if ([keyFiles[name] isKindOfClass:NSDictionary.class]) _keys[name] = keyFiles[name];
            }
        }
        if (keys) [keys writeToFile:[directory() stringByAppendingPathComponent:@"keys.json"] atomically:YES];
    }

    [catalog writeToFile:[directory() stringByAppendingPathComponent:@"catalog.json"] atomically:YES];
    [self setSounds:sounds];
    [self setScenes:scenes];
    BOOL refetch = NO;
    @synchronized (self) {
        [_onDisk removeAllObjects];
        [_onDisk addEntriesFromDictionary:files];
        _catalogProblem = nil;
        _lastSuccess = now();
        _fetching = NO;
        refetch = _refetch;
        _refetch = NO;
    }
    [self scanDisk];
    if (refetch) [self refresh];
    [self notify];
}

- (void)fetchFailed:(NSString *)problem {
    @synchronized (self) {
        _fetching = NO;
        _catalogProblem = problem;
        _lastAttempt = now();
        _pausedUntil = now() + 60;
    }
    [self notify];
}

- (void)accountChanged {
    _plusAtFetch = NO;
    _sessionAtFetch = 0;
    _lastSuccess = 0;
    [self refresh];
}

#pragma mark downloads

- (void)downloadScene:(SGAmbientCatalogScene *)scene { [self downloadItem:scene retry:NO]; }
- (void)downloadSound:(SGAmbientCatalogSound *)sound { [self downloadItem:sound retry:NO]; }

- (void)downloadAll {
    for (SGAmbientFile *file in [self everyFile]) [self enqueueFile:file userAsked:YES];
    [self pump];
}

- (NSArray<SGAmbientFile *> *)filesOfItem:(id)item {
    if ([item isKindOfClass:SGAmbientCatalogScene.class]) return [self filesOfScene:item];
    if ([item isKindOfClass:SGAmbientCatalogSound.class]) return [self filesOfSound:item];
    if ([item isKindOfClass:SGAmbientFile.class]) return @[item];
    return @[];
}

- (BOOL)isKnownItem:(id)item {
    return [item isKindOfClass:SGAmbientCatalogScene.class] || [item isKindOfClass:SGAmbientCatalogSound.class] || [item isKindOfClass:SGAmbientFile.class];
}

- (void)downloadItem:(id)item retry:(BOOL)retry {
    for (SGAmbientFile *file in [self filesOfItem:item]) [self enqueueFile:file userAsked:YES];
    if (retry) _pausedUntil = 0;
    [self pump];
}

- (void)enqueueItem:(id)item userAsked:(BOOL)asked {
    for (SGAmbientFile *file in [self filesOfItem:item]) [self enqueueFile:file userAsked:asked];
    [self pump];
}

- (void)enqueueFile:(SGAmbientFile *)file userAsked:(BOOL)asked {
    if (!file || file.downloaded) return;
    @synchronized (self) {
        SGAmbientJob *job = _jobs[file.name];
        if (!job) {
            job = [SGAmbientJob new];
            job.file = file;
            _jobs[file.name] = job;
            [_order addObject:job];
        }
        if (asked) job.userAsked = YES;
    }
}

- (void)watchNetwork {
    __weak typeof(self) weak = self;
    _monitor = nw_path_monitor_create();
    nw_path_monitor_set_queue(_monitor, _io);
    nw_path_monitor_set_update_handler(_monitor, ^(nw_path_t path) {
        typeof(self) self = weak;
        if (!self) return;
        self->_unmetered = !nw_path_is_expensive(path);
        if (self->_unmetered) [self pump];
    });
    nw_path_monitor_start(_monitor);
}

- (NSURLSession *)session {
    if (!_session) {
        NSURLSessionConfiguration *configuration = [NSURLSessionConfiguration defaultSessionConfiguration];
        configuration.timeoutIntervalForRequest = 60;
        configuration.HTTPMaximumConnectionsPerHost = 4;
        _session = [NSURLSession sessionWithConfiguration:configuration delegate:self delegateQueue:_netQueue];
    }
    return _session;
}

- (NSArray<SGAmbientJob *> *)jobsInOrder {
    @synchronized (self) { return [_order copy]; }
}

- (void)pump {
    if (_pumping) { _pumpAgain = YES; return; }
    _pumping = YES;
    do {
        _pumpAgain = NO;
        [self pumpOnce];
    } while (_pumpAgain);
    _pumping = NO;
}

- (void)pumpOnce {
    if (!_unmetered || now() < _pausedUntil) return;
    NSInteger running = 0;
    NSArray<SGAmbientJob *> *jobs = [self jobsInOrder];
    for (SGAmbientJob *job in jobs) if (job.running) running++;
    for (SGAmbientJob *job in jobs) {
        if (running >= SGAmbientMaxRunning) break;
        if (job.running || job.cancelled || job.file.downloaded) continue;
        if (job.notBefore > now()) continue;
        [self start:job];
        running++;
    }
}

- (void)start:(SGAmbientJob *)job {
    job.running = YES;
    if (!job.url.length) { [self askLink:job]; return; }
    [self transfer:job];
}

- (void)drop:(SGAmbientJob *)job {
    job.running = NO;
    @synchronized (self) {
        if (_jobs[job.file.name] == job) [_jobs removeObjectForKey:job.file.name];
        [_order removeObject:job];
    }
    [self pump];
}

- (void)fail:(SGAmbientJob *)job problem:(NSString *)problem refresh:(BOOL)refresh {
    job.running = NO;
    @synchronized (self) { _downloadProblem = problem; }
    job.retries += 1;
    job.notBefore = now() + MIN(3600, 30 * (1 << MIN(6, job.retries)));
    if (refresh) [self refreshSoon];
    [self notify];
    [self pump];
}

- (void)askLink:(SGAmbientJob *)job {
    job.linkAsks += 1;
    NSString *encoded = [job.file.name stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLPathAllowedCharacterSet];
    job.url = [SGAmbientFilesURL stringByAppendingString:encoded ?: job.file.name];
    job.expires = now() + 3600;
    [self transfer:job];
}

- (NSString *)partialPathOf:(SGAmbientJob *)job {
    return [[directory() stringByAppendingPathComponent:job.file.name] stringByAppendingString:@".part"];
}

- (void)transfer:(SGAmbientJob *)job {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:job.url]];
    NSDictionary *part = [NSFileManager.defaultManager attributesOfItemAtPath:[self partialPathOf:job] error:nil];
    unsigned long long offset = [part[NSFileSize] unsignedLongLongValue];
    if (offset) [request setValue:[NSString stringWithFormat:@"bytes=%llu-", offset] forHTTPHeaderField:@"Range"];
    NSURLSessionDataTask *task = [[self session] dataTaskWithRequest:request];
    job.task = task;
    job.taskID = task.taskIdentifier;
    job.startOffset = offset;
    job.received = offset;
    [task resume];
}

- (SGAmbientJob *)jobForTask:(NSURLSessionTask *)task {
    @synchronized (self) {
        for (SGAmbientJob *job in _order) if (job.task == task || (task.taskIdentifier && job.taskID == task.taskIdentifier)) return job;
    }
    return nil;
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition disposition))completionHandler {
    SGAmbientJob *job = [self jobForTask:dataTask];
    NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
    job.status = status;
    if (status >= 400) {
        completionHandler(NSURLSessionResponseCancel);
        return;
    }
    NSHTTPURLResponse *http = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
    NSString *range = http.allHeaderFields[@"Content-Range"];
    NSRange dash = [range rangeOfString:@"-"];
    if ([range hasPrefix:@"bytes "] && dash.location != NSNotFound) {
        unsigned long long start = [[range substringWithRange:NSMakeRange(6, dash.location - 6)] longLongValue];
        job.startOffset = start;
        job.received = start;
    }
    NSString *partial = [self partialPathOf:job];
    if (![NSFileManager.defaultManager fileExistsAtPath:partial]) [NSFileManager.defaultManager createFileAtPath:partial contents:nil attributes:nil];
    job.handle = [NSFileHandle fileHandleForWritingAtPath:partial];
    [job.handle seekToEndOfFile];
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
    SGAmbientJob *job = [self jobForTask:dataTask];
    if (!job) return;
    @try {
        [job.handle writeData:data];
    } @catch (NSException *exception) {
        job.writeFailed = YES;
        [dataTask cancel];
        return;
    }
    job.received += data.length;
    [self notifyProgress];
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    SGAmbientJob *job = [self jobForTask:task];
    if (!job) return;
    [self ended:job error:error status:job.status writeFailed:job.writeFailed];
}

- (void)ended:(SGAmbientJob *)job error:(NSError *)error status:(NSInteger)status writeFailed:(BOOL)writeFailed {
    @try { [job.handle closeFile]; } @catch (NSException *exception) {}
    job.handle = nil;
    if (status >= 400) {
        [self fail:job problem:[self problemForStatus:status] refresh:(status == 401 || status == 403)];
        return;
    }
    if (error || writeFailed) {
        if (job.retries < 6) [self fail:job problem:@"The connection dropped. Check it and try again." refresh:NO];
        else [self fail:job problem:@"Try again later" refresh:NO];
        return;
    }
    [self verify:job];
}

- (void)verify:(SGAmbientJob *)job {
    NSString *partial = [self partialPathOf:job];
    NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:partial error:nil];
    unsigned long long size = [attributes[NSFileSize] unsignedLongLongValue];
    if (job.file.size && size != job.file.size) {
        job.hashFailures += 1;
        [NSFileManager.defaultManager removeItemAtPath:partial error:nil];
        [self fail:job problem:@"The download came out incomplete. Try again." refresh:NO];
        return;
    }
    if (job.file.sha256.length) {
        SGAmbientCipherFile *cipher = [SGAmbientCipherFile openPath:partial key:SGAmbientKeyForFile(job.file.name) iv:SGAmbientIVForFile(job.file.name)];
        CC_SHA256_CTX context;
        CC_SHA256_Init(&context);
        unsigned char buffer[256 * 1024];
        unsigned long long offset = 0;
        for (;;) {
            unsigned long long got = [cipher readAt:offset length:sizeof buffer into:buffer];
            if (!got) break;
            CC_SHA256_Update(&context, buffer, (CC_LONG)got);
            offset += got;
        }
        unsigned char digest[CC_SHA256_DIGEST_LENGTH];
        CC_SHA256_Final(digest, &context);
        NSMutableString *hex = [NSMutableString string];
        for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
        if ([hex caseInsensitiveCompare:job.file.sha256] != NSOrderedSame) {
            job.hashFailures += 1;
            [NSFileManager.defaultManager removeItemAtPath:partial error:nil];
            [self fail:job problem:@"The file did not check out. Try again." refresh:NO];
            return;
        }
    }
    [NSFileManager.defaultManager removeItemAtPath:job.file.devPath error:nil];
    [NSFileManager.defaultManager moveItemAtPath:partial toPath:job.file.devPath error:nil];
    job.received = job.file.size;
    @synchronized (self) { _downloadProblem = nil; }
    [self drop:job];
    [self notify];
}

- (void)remove:(SGAmbientFile *)file {
    if (!file) return;
    [NSFileManager.defaultManager removeItemAtPath:file.devPath error:nil];
    SGAmbientJob *job = _jobs[file.name];
    if (job) {
        [job.task cancel];
        [self drop:job];
    }
    [self notify];
}

- (void)deleteScene:(SGAmbientCatalogScene *)scene {
    for (SGAmbientFile *file in [self filesOfScene:scene]) if (![self fileIsElsewhere:file than:scene]) [self remove:file];
}

- (void)deleteSound:(SGAmbientCatalogSound *)sound {
    for (SGAmbientFile *file in [self filesOfSound:sound]) if (![self fileIsElsewhere:file than:sound]) [self remove:file];
}

- (BOOL)fileIsElsewhere:(SGAmbientFile *)file than:(id)item {
    for (SGAmbientCatalogScene *scene in _scenes) {
        if ([self filesOfScene:scene].count && [[self filesOfScene:scene] containsObject:file] && ![item isEqual:scene]) return YES;
    }
    for (SGAmbientCatalogSound *sound in _sounds) {
        if ([[self filesOfSound:sound] containsObject:file] && ![item isEqual:sound]) return YES;
    }
    return NO;
}

- (void)sweep {
    for (SGAmbientFile *file in [self everyFile]) if (!file.unlocked) [self remove:file];
}

- (void)dealloc { nw_path_monitor_cancel(_monitor); [_session invalidateAndCancel]; }

@end
