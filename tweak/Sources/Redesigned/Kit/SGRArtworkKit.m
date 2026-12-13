#import <objc/runtime.h>
#import <os/lock.h>
#import <float.h>
#import "Core/SGCore.h"
#import "SGRArtworkKit.h"
#import "SGRBridges.h"
#import "SGRTokens.h"

#pragma mark - shared stores

static NSMutableDictionary<NSString *, SGDiskCache *> *SGRCaches;
static NSMutableDictionary<NSString *, SGImageJob *> *SGRJobs;

static void SGREnsureGlobals(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGRCaches = [NSMutableDictionary dictionary];
        SGRJobs = [NSMutableDictionary dictionary];
    });
}

SGDiskCache *SGRSharedArtworkCache(void) {
    return [SGDiskCache cacheNamed:@"Covers" byteCap:256ull * 1024 * 1024 maxAge:60 * 24 * 60 * 60];
}

static NSOperationQueue *SGRArtworkWorkQueue(void) {
    static NSOperationQueue *queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = [NSOperationQueue new];
        queue.qualityOfService = NSQualityOfServiceUserInitiated;
    });
    return queue;
}

#pragma mark - SGDiskEntry

@implementation SGDiskEntry
+ (instancetype)entryWritten:(double)written used:(double)used bytes:(unsigned long long)bytes {
    SGDiskEntry *entry = [SGDiskEntry new];
    entry.written = written;
    entry.used = used;
    entry.bytes = bytes;
    return entry;
}
@end

#pragma mark - SGDiskCache

@interface SGDiskCache () {
    dispatch_queue_t _queue;
    os_unfair_lock _lock;
}
@property (nonatomic, copy) NSString *name;
@property (nonatomic) unsigned long long cap;
@property (nonatomic) NSTimeInterval maxAge;
@property (nonatomic, strong) NSMutableDictionary<NSString *, SGDiskEntry *> *entries;
@property (nonatomic) unsigned long long total;
@property (nonatomic, readwrite) NSURL *folder;
@end

@implementation SGDiskCache

- (instancetype)initWithName:(NSString *)name byteCap:(unsigned long long)byteCap maxAge:(NSTimeInterval)maxAge {
    if ((self = [super init])) {
        _name = [name copy];
        _cap = byteCap;
        _maxAge = maxAge;
        _lock = OS_UNFAIR_LOCK_INIT;
        _entries = [NSMutableDictionary dictionary];
        _queue = dispatch_queue_create("spotifyglass.redesign.artwork.cache", DISPATCH_QUEUE_SERIAL);
        NSURL *caches = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
        _folder = [[caches URLByAppendingPathComponent:[NSString stringWithFormat:@"Spour/%@", name] isDirectory:YES] URLByStandardizingPath];
        [NSFileManager.defaultManager createDirectoryAtURL:_folder withIntermediateDirectories:YES attributes:nil error:NULL];
        [self list];
    }
    return self;
}

+ (instancetype)cacheNamed:(NSString *)name byteCap:(unsigned long long)byteCap maxAge:(NSTimeInterval)maxAge {
    SGREnsureGlobals();
    @synchronized (SGRCaches) {
        SGDiskCache *cache = SGRCaches[name];
        if (!cache) {
            cache = [[SGDiskCache alloc] initWithName:name byteCap:byteCap maxAge:maxAge];
            SGRCaches[name] = cache;
        }
        return cache;
    }
}

- (NSURL *)fileNamed:(NSString *)name { return [self.folder URLByAppendingPathComponent:name]; }

- (BOOL)expired:(SGDiskEntry *)entry now:(double)now {
    return entry.written > 0 && now - entry.written > self.maxAge;
}

- (void)list {
    NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:self.folder
                                                        includingPropertiesForKeys:@[NSURLContentModificationDateKey, NSURLFileSizeKey]
                                                                           options:NSDirectoryEnumerationSkipsHiddenFiles error:NULL] ?: @[];
    os_unfair_lock_lock(&_lock);
    [self.entries removeAllObjects];
    _total = 0;
    for (NSURL *file in files) {
        NSDate *written = nil;
        NSNumber *size = nil;
        [file getResourceValue:&written forKey:NSURLContentModificationDateKey error:NULL];
        [file getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
        SGDiskEntry *entry = [SGDiskEntry entryWritten:written.timeIntervalSince1970
                                                  used:written.timeIntervalSince1970
                                                 bytes:size.unsignedLongLongValue];
        self.entries[file.lastPathComponent] = entry;
        _total += entry.bytes;
    }
    os_unfair_lock_unlock(&_lock);
    [self prune];
}

- (void)noteFile:(NSString *)name bytes:(unsigned long long)bytes {
    if (!name.length) return;
    double now = NSDate.date.timeIntervalSince1970;
    os_unfair_lock_lock(&_lock);
    SGDiskEntry *entry = self.entries[name];
    if (entry) _total -= entry.bytes;
    entry = [SGDiskEntry entryWritten:now used:now bytes:bytes];
    self.entries[name] = entry;
    _total += bytes;
    os_unfair_lock_unlock(&_lock);
    if (_total > self.cap) [self prune];
}

- (void)forget:(NSString *)name removingFile:(BOOL)remove {
    if (!name.length) return;
    os_unfair_lock_lock(&_lock);
    SGDiskEntry *entry = self.entries[name];
    if (entry) {
        _total -= entry.bytes;
        [self.entries removeObjectForKey:name];
    }
    os_unfair_lock_unlock(&_lock);
    if (remove) [NSFileManager.defaultManager removeItemAtURL:[self fileNamed:name] error:NULL];
}

- (void)prune {
    double now = NSDate.date.timeIntervalSince1970;
    NSMutableArray<NSString *> *doomed = [NSMutableArray array];
    os_unfair_lock_lock(&_lock);
    for (NSString *key in self.entries.allKeys) {
        if ([self expired:self.entries[key] now:now]) [doomed addObject:key];
    }
    for (NSString *key in doomed) {
        _total -= self.entries[key].bytes;
        [self.entries removeObjectForKey:key];
    }
    while (_total > self.cap && self.entries.count) {
        NSString *oldest = nil;
        double least = DBL_MAX;
        for (NSString *key in self.entries) {
            if (self.entries[key].used < least) { least = self.entries[key].used; oldest = key; }
        }
        if (!oldest) break;
        _total -= self.entries[oldest].bytes;
        [self.entries removeObjectForKey:oldest];
        [doomed addObject:oldest];
    }
    os_unfair_lock_unlock(&_lock);
    for (NSString *key in doomed) [NSFileManager.defaultManager removeItemAtURL:[self fileNamed:key] error:NULL];
}

- (NSInteger)stateOf:(NSString *)name {
    if (!name.length) return 0;
    os_unfair_lock_lock(&_lock);
    SGDiskEntry *entry = self.entries[name];
    BOOL present = entry != nil && [NSFileManager.defaultManager fileExistsAtPath:[self fileNamed:name].path];
    NSInteger state = !present ? 0 : ([self expired:entry now:NSDate.date.timeIntervalSince1970] ? 2 : 1);
    os_unfair_lock_unlock(&_lock);
    return state;
}

- (BOOL)contains:(NSString *)name {
    return name.length && [NSFileManager.defaultManager fileExistsAtPath:[self fileNamed:name].path];
}

- (NSData *)dataForKey:(NSString *)key {
    if (!key.length) return nil;
    return [NSData dataWithContentsOfURL:[self fileForKey:key]];
}

- (void)read:(NSString *)key done:(void (^)(NSData *))done {
    if (!done) return;
    dispatch_async(_queue, ^{
        NSData *data = [self dataForKey:key];
        dispatch_async(dispatch_get_main_queue(), ^{ done(data); });
    });
}

- (void)setData:(NSData *)data forKey:(NSString *)key {
    if (!data || !key.length) return;
    if ([data writeToURL:[self fileForKey:key] atomically:YES]) [self noteFile:key bytes:data.length];
}

- (void)removeKey:(NSString *)key { [self forget:key removingFile:YES]; }

- (NSURL *)fileForKey:(NSString *)key { return [self fileNamed:key]; }

- (NSURL *)keepFile:(NSURL *)file forKey:(NSString *)key {
    if (!file || !key.length) return nil;
    NSURL *destination = [self fileForKey:key];
    [NSFileManager.defaultManager removeItemAtURL:destination error:NULL];
    if (![NSFileManager.defaultManager copyItemAtURL:file toURL:destination error:NULL]) return nil;
    NSNumber *size = nil;
    [destination getResourceValue:&size forKey:NSURLFileSizeKey error:NULL];
    [self noteFile:key bytes:size.unsignedLongLongValue];
    return destination;
}

- (void)used:(NSString *)key {
    if (!key.length) return;
    os_unfair_lock_lock(&_lock);
    self.entries[key].used = NSDate.date.timeIntervalSince1970;
    os_unfair_lock_unlock(&_lock);
}

@end

#pragma mark - SGLoadTicket

@interface SGLoadTicket ()
@property (nonatomic, copy) void (^cancelBlock)(void);
@property (nonatomic, readwrite, getter=isCancelled) BOOL cancelled;
@end

@implementation SGLoadTicket

- (instancetype)initWithCancel:(void (^)(void))cancel {
    if ((self = [super init])) _cancelBlock = [cancel copy];
    return self;
}

- (void)cancel {
    if (self.cancelled) return;
    self.cancelled = YES;
    if (self.cancelBlock) self.cancelBlock();
}

@end

#pragma mark - SGPoolEntry

@implementation SGPoolEntry
@end

#pragma mark - SGImageJob

@implementation SGImageJob

- (void)finishWithImage:(UIImage *)image error:(NSError *)error {
    if (self.over && !image) return;
    self.over = YES;
    NSArray<SGImageWaiter *> *waiters = [self.waiters copy];
    self.waiters = [NSMutableArray array];
    SGREnsureGlobals();
    @synchronized (SGRJobs) {
        if (SGRJobs[self.key] == self) [SGRJobs removeObjectForKey:self.key];
    }
    for (SGImageWaiter *waiter in waiters) {
        if (waiter.done) waiter.done(image, error);
    }
}

@end

#pragma mark - SGImageWaiter

@implementation SGImageWaiter
@end

#pragma mark - SGArtworkDownload

@implementation SGArtworkDownload

- (instancetype)init {
    if ((self = [super init])) _waiting = [NSMutableArray array];
    return self;
}

- (void)finishWithImage:(UIImage *)image error:(NSError *)error {
    NSArray<SGArtworkWaiter *> *waiting = [self.waiting copy];
    [self.waiting removeAllObjects];
    for (SGArtworkWaiter *waiter in waiting) {
        if (waiter.done) waiter.done(image, error);
    }
}

@end

#pragma mark - SGArtworkWaiter

@implementation SGArtworkWaiter
@end

#pragma mark - SGArtworkTicket

@implementation SGArtworkTicket {
    NSString *_name;
    SGArtworkDownload *_download;
    SGArtworkWaiter *_waiter;
    NSURLSessionTask *_task;
}

- (instancetype)initWithName:(NSString *)name download:(SGArtworkDownload *)download waiter:(SGArtworkWaiter *)waiter task:(NSURLSessionTask *)task {
    _name = [name copy];
    _download = download;
    _waiter = waiter;
    _task = task;
    return self;
}

- (void)cancel {
    [_task cancel];
    [_download.waiting removeObject:_waiter];
}

- (id)forwardingTargetForSelector:(SEL)selector { return _download; }

- (NSMethodSignature *)methodSignatureForSelector:(SEL)selector {
    NSMethodSignature *signature = [_download methodSignatureForSelector:selector];
    return signature ?: [NSObject instanceMethodSignatureForSelector:selector];
}

- (void)forwardInvocation:(NSInvocation *)invocation {
    if ([_download respondsToSelector:invocation.selector]) [invocation invokeWithTarget:_download];
}

@end

#pragma mark - SGRCoverStandInWatcher

@interface SGRCoverStandInWatcher ()
@property (nonatomic, strong) id<NSObject> observer;
@end

@implementation SGRCoverStandInWatcher

+ (instancetype)watcherForStandIn:(SGRCoverStandIn *)standIn {
    SGRCoverStandInWatcher *watcher = [SGRCoverStandInWatcher new];
    watcher.standIn = standIn;
    objc_setAssociatedObject(standIn, "coverStandInWatcher", watcher, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return watcher;
}

- (instancetype)init {
    if ((self = [super init])) {
        __weak typeof(self) weakSelf = self;
        _observer = [NSNotificationCenter.defaultCenter addObserverForName:SGRNowPlayingArtworkDidChangeNotification
                                                                    object:nil
                                                                     queue:NSOperationQueue.mainQueue
                                                                usingBlock:^(NSNotification *note) {
            [weakSelf artworkDidChange:note];
        }];
    }
    return self;
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self.observer]; }

- (void)artworkDidChange:(id)note {
    SGRCoverStandIn *standIn = self.standIn;
    if (!standIn) return;
    NSString *track = nil;
    UIImage *image = SGRNowPlayingArtwork(&track, NULL);
    standIn.picture = image;
    standIn.track = track;
    standIn.waits += 1;
}

- (void)playerStateDidChange:(id)state { [self artworkDidChange:state]; }
- (void)followUpNext:(id)next { [self artworkDidChange:next]; }
- (void)playerUpNextDidChange:(id)next { [self artworkDidChange:next]; }
- (void)coverListPanned:(id)note { [self artworkDidChange:note]; }

@end

#pragma mark - loading

SGLoadTicket *SGRLoadArtwork(NSURL *url, void (^done)(UIImage *, NSError *)) {
    SGREnsureGlobals();
    NSString *key = url.absoluteString ?: @"";
    SGImageJob *job;
    @synchronized (SGRJobs) {
        job = SGRJobs[key];
        if (!job) {
            job = [SGImageJob new];
            job.key = key;
            job.url = url;
            job.asked = CACurrentMediaTime();
            job.waiters = [NSMutableArray array];
            SGRJobs[key] = job;
        }
    }
    __weak SGImageJob *weakJob = job;
    SGLoadTicket *ticket = [[SGLoadTicket alloc] initWithCancel:^{
        weakJob.over = YES;
        [weakJob.task cancel];
        [(SGArtworkTicket *)objc_getAssociatedObject(weakJob, "artworkTicket") cancel];
    }];
    SGImageWaiter *waiter = [SGImageWaiter new];
    waiter.ticket = ticket;
    waiter.done = done;
    @synchronized (job.waiters) { [job.waiters addObject:waiter]; }
    if (job.work || job.task) return ticket;

    SGDiskCache *cache = SGRSharedArtworkCache();
    if ([cache contains:key] || url.isFileURL) {
        NSBlockOperation *work = [NSBlockOperation blockOperationWithBlock:^{
            NSData *data = [cache dataForKey:key] ?: [NSData dataWithContentsOfURL:url];
            UIImage *image = data ? [UIImage imageWithData:data] : nil;
            NSError *error = image ? nil : [NSError errorWithDomain:@"SGRArtwork" code:1 userInfo:@{NSLocalizedDescriptionKey: @"The artwork could not be read."}];
            dispatch_async(dispatch_get_main_queue(), ^{ [job finishWithImage:image error:error]; });
        }];
        job.work = work;
        [SGRArtworkWorkQueue() addOperation:work];
    } else {
        // Server hook: an artwork from a service. There is no task here; the service that fetches it
        // finishes this download, and every waiter hears the answer. Chroma's would be a chroma.pw
        // request, made through SGRSetLookServiceHandler() (SGRLookKit.h).
        SGArtworkDownload *download = [SGArtworkDownload new];
        SGArtworkWaiter *artWaiter = [SGArtworkWaiter new];
        __weak SGImageJob *weakRemoteJob = job;
        artWaiter.done = ^(UIImage *image, NSError *error) { [weakRemoteJob finishWithImage:image error:error]; };
        download.waiting = [NSMutableArray arrayWithObject:artWaiter];
        objc_setAssociatedObject(job, "artworkDownload", download, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        SGArtworkTicket *artTicket = [[SGArtworkTicket alloc] initWithName:key download:download waiter:artWaiter task:nil];
        objc_setAssociatedObject(job, "artworkTicket", artTicket, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return ticket;
}
