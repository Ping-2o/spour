#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"
#import "LocalFiles.h"
#import "LocalLibrary.h"

NSString *const SGLocalUnknownAlbum = @"Unknown Album";
NSString *const SGLocalUnknownArtist = @"Unknown Artist";
NSString *const SGLocalVariousArtists = @"Various Artists";

static NSString *const kLocalCacheName = @"library.plist";

NSString *SGLocalRootPath(void) {
    static NSString *root;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        root = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        if (!root.length) root = NSTemporaryDirectory();
    });
    return root;
}

NSString *SGLocalLibraryPath(void) {
    return [SGLocalRootPath() stringByAppendingPathComponent:@"spoti.pw/LocalFiles"];
}

NSString *SGLocalThumbsPath(void) {
    return [SGLocalLibraryPath() stringByAppendingPathComponent:@"Thumbs"];
}

BOOL SGLocalAudioFile(NSString *path) {
    static NSSet *extensions;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        extensions = [NSSet setWithArray:@[ @"mp3", @"m4a", @"m4b", @"mp4", @"alac", @"flac", @"wav",
                                           @"aiff", @"aif", @"aifc", @"ogg", @"opus", @"caf" ]];
    });
    return [extensions containsObject:path.pathExtension.lowercaseString];
}

static NSString *SGLocalEncoded(NSString *text) {
    static NSCharacterSet *kept;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *set = [NSMutableCharacterSet alphanumericCharacterSet];
        [set addCharactersInString:@"-._~"];
        kept = set;
    });
    return [text stringByAddingPercentEncodingWithAllowedCharacters:kept] ?: @"";
}

static NSString *SGLocalDecoded(NSString *text) {
    return [text stringByRemovingPercentEncoding] ?: text;
}

#pragma mark - SGLocalTrack

@implementation SGLocalTrack

+ (instancetype)trackWithURI:(NSString *)URI {
    SGLocalTrack *track = [SGLocalTrack new];
    track.URI = URI;
    NSArray<NSString *> *parts = [URI componentsSeparatedByString:@":"];
    if (parts.count >= 6 && [parts[0] isEqualToString:@"spotify"] && [parts[1] isEqualToString:@"local"]) {
        track.artist = SGLocalDecoded(parts[2]);
        track.album = SGLocalDecoded(parts[3]);
        track.title = SGLocalDecoded(parts[4]);
        track.seconds = parts[5].integerValue;
    }
    return track;
}
@end

#pragma mark - SGLocalListedTrack

@implementation SGLocalListedTrack
@end

#pragma mark - SGLocalSong

@implementation SGLocalSong

- (NSString *)title {
    if (self.tagTitle.length) return self.tagTitle;
    NSString *name = self.file.URLByDeletingPathExtension.lastPathComponent;
    return name.length ? name : @"Untitled";
}

- (NSString *)artist {
    if (self.tagArtist.length) return self.tagArtist;
    if (self.albumArtist.length) return self.albumArtist;
    NSString *folder = self.folder.lastPathComponent;
    return folder.length ? folder : SGLocalUnknownArtist;
}

- (NSString *)album {
    if (self.tagAlbum.length) return self.tagAlbum;
    NSString *folder = self.folder.lastPathComponent;
    return folder.length ? folder : SGLocalUnknownAlbum;
}

- (NSString *)shelfArtist { return self.albumArtist.length ? self.albumArtist : self.artist; }
- (NSString *)albumTitle { return self.tagAlbum.length ? self.tagAlbum : self.album; }

- (BOOL)untagged { return !self.tagTitle.length && !self.tagArtist.length && !self.tagAlbum.length; }
- (BOOL)wantsTags { return self.untagged || !self.hasCover; }

- (NSString *)builtURI {
    return [NSString stringWithFormat:@"spotify:local:%@:%@:%@:%ld",
            SGLocalEncoded(self.artist), SGLocalEncoded(self.album), SGLocalEncoded(self.title),
            (long)lround(self.duration)];
}

- (NSString *)readIdentity {
    NSDictionary *values = [self.file resourceValuesForKeys:@[ NSURLFileSizeKey, NSURLContentModificationDateKey ] error:NULL];
    unsigned long long size = [values[NSURLFileSizeKey] unsignedLongLongValue];
    double date = [values[NSURLContentModificationDateKey] timeIntervalSince1970];
    return [NSString stringWithFormat:@"%llu-%.0f", size, date];
}

- (NSString *)identity {
    return [NSString stringWithFormat:@"%llu-%.0f", self.size, self.added.timeIntervalSince1970];
}

- (NSDictionary *)dictionary {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"identity"] = self.identity ?: @"";
    d[@"path"] = self.file.path ?: @"";
    d[@"relative"] = self.relativePath ?: @"";
    d[@"folder"] = self.folder ?: @"";
    d[@"size"] = @(self.size);
    d[@"added"] = @(self.added.timeIntervalSince1970);
    d[@"duration"] = @(self.duration);
    d[@"bitRate"] = @(self.bitRate);
    d[@"year"] = @(self.year);
    d[@"track"] = @(self.trackNumber);
    d[@"trackCount"] = @(self.trackCount);
    d[@"disc"] = @(self.discNumber);
    d[@"hasCover"] = @(self.hasCover);
    d[@"explicit"] = @(self.explicitRated);
    d[@"writable"] = @(self.writable);
    d[@"listed"] = @(self.listed);
    if (self.tagTitle) d[@"title"] = self.tagTitle;
    if (self.tagArtist) d[@"artist"] = self.tagArtist;
    if (self.tagAlbum) d[@"album"] = self.tagAlbum;
    if (self.albumArtist) d[@"albumArtist"] = self.albumArtist;
    if (self.genre) d[@"genre"] = self.genre;
    if (self.format) d[@"format"] = self.format;
    if (self.URI) d[@"URI"] = self.URI;
    if (self.listedCover) d[@"listedCover"] = self.listedCover;
    return d;
}

+ (instancetype)songWithDictionary:(NSDictionary *)dictionary {
    SGLocalSong *song = [SGLocalSong new];
    NSString *path = dictionary[@"path"];
    if (path.length) song.file = [NSURL fileURLWithPath:path];
    song.relativePath = dictionary[@"relative"];
    song.folder = dictionary[@"folder"];
    song.tagTitle = dictionary[@"title"];
    song.tagArtist = dictionary[@"artist"];
    song.tagAlbum = dictionary[@"album"];
    song.albumArtist = dictionary[@"albumArtist"];
    song.genre = dictionary[@"genre"];
    song.year = [dictionary[@"year"] integerValue];
    song.trackNumber = [dictionary[@"track"] integerValue];
    song.trackCount = [dictionary[@"trackCount"] integerValue];
    song.discNumber = [dictionary[@"disc"] integerValue];
    song.duration = [dictionary[@"duration"] doubleValue];
    song.bitRate = [dictionary[@"bitRate"] doubleValue];
    song.size = [dictionary[@"size"] unsignedLongLongValue];
    song.added = [NSDate dateWithTimeIntervalSince1970:[dictionary[@"added"] doubleValue]];
    song.hasCover = [dictionary[@"hasCover"] boolValue];
    song.explicitRated = [dictionary[@"explicit"] boolValue];
    song.writable = [dictionary[@"writable"] boolValue];
    song.listed = [dictionary[@"listed"] boolValue];
    song.format = dictionary[@"format"];
    song.URI = dictionary[@"URI"];
    song.listedCover = dictionary[@"listedCover"];
    return song;
}
@end

#pragma mark - groups

@implementation SGLocalAlbum
- (SGLocalSong *)coverSong {
    for (SGLocalSong *song in self.songs)
        if (song.hasCover) return song;
    for (SGLocalSong *song in self.songs)
        if (song.hasFolderCover) return song;
    return self.songs.firstObject;
}
@end

@implementation SGLocalArtist
- (BOOL)ownFolder {
    NSString *folder = nil;
    for (SGLocalSong *song in self.songs) {
        if (!folder) folder = song.folder;
        else if (![folder isEqualToString:song.folder]) return NO;
    }
    return folder != nil;
}
@end

@implementation SGLocalFolderListing
@end

#pragma mark - matching

static NSString *SGLocalFolded(NSString *text) {
    NSString *folded = [[text stringByFoldingWithOptions:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch
                                                  locale:nil] lowercaseString];
    NSMutableString *out = [NSMutableString stringWithCapacity:folded.length];
    BOOL space = NO;
    for (NSUInteger i = 0; i < folded.length; i++) {
        unichar c = [folded characterAtIndex:i];
        if ([[NSCharacterSet alphanumericCharacterSet] characterIsMember:c]) {
            if (space && out.length) [out appendString:@" "];
            space = NO;
            [out appendFormat:@"%C", c];
        } else {
            space = YES;
        }
    }
    return out;
}

static double SGLocalSimilarity(NSString *a, NSString *b) {
    NSString *fa = SGLocalFolded(a ?: @""), *fb = SGLocalFolded(b ?: @"");
    if (!fa.length || !fb.length) return 0;
    if ([fa isEqualToString:fb]) return 1;
    NSArray *ta = [fa componentsSeparatedByString:@" "], *tb = [fb componentsSeparatedByString:@" "];
    NSSet *sa = [NSSet setWithArray:ta], *sb = [NSSet setWithArray:tb];
    NSUInteger shared = 0;
    for (NSString *token in sa)
        if ([sb containsObject:token]) shared++;
    double overlap = (double)shared / MAX(sa.count, sb.count);
    BOOL contained = [fa rangeOfString:fb].location != NSNotFound || [fb rangeOfString:fa].location != NSNotFound;
    return MAX(overlap, contained ? 0.8 : 0);
}

@implementation SGLocalMatch

+ (instancetype)matchWithDictionary:(NSDictionary *)dictionary {
    SGLocalMatch *match = [SGLocalMatch new];
    match.title = dictionary[@"trackName"];
    match.artist = dictionary[@"artistName"];
    match.album = dictionary[@"collectionName"];
    match.albumArtist = dictionary[@"artistName"];
    match.genre = dictionary[@"primaryGenreName"];
    match.source = @"Apple Music";
    match.catalogID = [dictionary[@"collectionId"] description];
    match.year = [[dictionary[@"releaseDate"] description] substringToIndex:MIN(4, [[dictionary[@"releaseDate"] description] length])].integerValue;
    match.track = [dictionary[@"trackNumber"] integerValue];
    match.trackCount = [dictionary[@"trackCount"] integerValue];
    match.disc = [dictionary[@"discNumber"] integerValue];
    match.duration = [dictionary[@"trackTimeMillis"] doubleValue] / 1000.0;
    NSString *explicit = [dictionary[@"trackExplicitness"] description];
    match.explicitRating = [explicit isEqualToString:@"explicit"];
    NSString *artwork = dictionary[@"artworkUrl100"];
    if ([artwork isKindOfClass:NSString.class]) match.coverURL = [NSURL URLWithString:artwork];
    return match;
}

- (double)scoreForSong:(SGLocalSong *)song {
    double title = SGLocalSimilarity(self.title, song.title);
    double artist = SGLocalSimilarity(self.artist, song.artist);
    double album = SGLocalSimilarity(self.album, song.albumTitle);
    double length = 0.5;
    if (self.duration > 1 && song.duration > 1) {
        double difference = fabs(self.duration - song.duration);
        length = MAX(0, 1 - difference / MAX(15, song.duration * 0.06));
    }
    return 0.6 * title + 0.22 * artist + 0.1 * album + 0.08 * length;
}
@end

void SGLocalSuggestForSong(SGLocalSong *song, void (^done)(NSArray<SGLocalMatch *> *, NSString *)) {
    if (!done) return;
    NSString *term = [NSString stringWithFormat:@"%@ %@", song.title, song.artist];
    NSURLComponents *components = [NSURLComponents componentsWithString:@"https://itunes.apple.com/search"];
    components.queryItems = @[ [NSURLQueryItem queryItemWithName:@"term" value:term],
                               [NSURLQueryItem queryItemWithName:@"entity" value:@"song"],
                               [NSURLQueryItem queryItemWithName:@"media" value:@"music"],
                               [NSURLQueryItem queryItemWithName:@"limit" value:@"10"] ];
    NSURL *url = components.URL;
    if (!url) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(@[], @"iTunes did not answer"); });
        return;
    }
    [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSMutableArray<SGLocalMatch *> *matches = [NSMutableArray array];
        if (data.length && !error) {
            NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            NSArray *results = [json[@"results"] isKindOfClass:NSArray.class] ? json[@"results"] : @[];
            for (NSDictionary *result in results)
                if ([result isKindOfClass:NSDictionary.class]) [matches addObject:[SGLocalMatch matchWithDictionary:result]];
        }
        [matches sortUsingComparator:^NSComparisonResult(SGLocalMatch *a, SGLocalMatch *b) {
            return [@([b scoreForSong:song]) compare:@([a scoreForSong:song])];
        }];
        dispatch_async(dispatch_get_main_queue(), ^{
            done(matches, matches.count ? nil : @"iTunes did not answer");
        });
    }] resume];
}

#pragma mark - saving

@implementation SGLocalSaveItem
@end

@implementation SGLocalInfoEditor

+ (SGLocalSaveItem *)saveTags:(SGLocalTags *)tags cover:(NSData *)cover forSong:(SGLocalSong *)song {
    SGLocalSaveItem *item = [SGLocalSaveItem new];
    item.uri = song.URI;
    item.file = song.file;
    item.tags = tags;
    item.cover = cover;
    NSInteger change = 0;
    if (![tags.title isEqual:song.tagTitle]) change++;
    if (![tags.artist isEqual:song.tagArtist]) change++;
    if (![tags.album isEqual:song.tagAlbum]) change++;
    if (![tags.albumArtist isEqual:song.albumArtist]) change++;
    if (tags.year != song.year) change++;
    if (tags.trackNumber != song.trackNumber) change++;
    if (cover) change++;
    item.change = change;

    NSString *problem = [tags writeToFile:song.file cover:cover];
    if (problem) {
        item.error = [NSError errorWithDomain:@"SGLocalFiles" code:1
                                    userInfo:@{ NSLocalizedDescriptionKey: problem }];
        return item;
    }
    SGLocalTags *reread = [SGLocalTags tagsForFile:song.file];
    song.tagTitle = reread.title;
    song.tagArtist = reread.artist;
    song.tagAlbum = reread.album;
    song.albumArtist = reread.albumArtist;
    song.genre = reread.genre;
    song.year = reread.year;
    song.trackNumber = reread.trackNumber;
    song.trackCount = reread.trackCount;
    song.discNumber = reread.discNumber;
    song.duration = reread.duration;
    song.hasCover = reread.hasCover;
    song.explicitRated = reread.ratedExplicit;
    song.writable = reread.writable;
    song.bitRate = reread.bitRate;
    NSDictionary *values = [song.file resourceValuesForKeys:@[ NSURLFileSizeKey ] error:NULL];
    song.size = [values[NSURLFileSizeKey] unsignedLongLongValue];
    song.URI = song.builtURI;
    item.resultURI = song.URI;
    [[SGLocalLibrary shared] renamed:song.file.path];
    return item;
}
@end

#pragma mark - library

@implementation SGLocalLibrary {
    NSArray<SGLocalSong *> *_songs;
    NSArray<SGLocalAlbum *> *_albums;
    NSArray<SGLocalArtist *> *_artists;
    NSDictionary<NSString *, SGLocalSong *> *_byPath;
    NSDictionary<NSString *, SGLocalSong *> *_byURI;
    BOOL _loaded;
    BOOL _loading;
    BOOL _again;
    double _scannedAt;
    NSMutableArray<void (^)(void)> *_waiting;
    dispatch_queue_t _queue;
}

+ (instancetype)shared {
    static SGLocalLibrary *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGLocalLibrary new]; });
    return shared;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _songs = @[];
    _albums = @[];
    _artists = @[];
    _byPath = @{};
    _byURI = @{};
    _waiting = [NSMutableArray array];
    _queue = dispatch_queue_create("pw.spoti.local.files", DISPATCH_QUEUE_SERIAL);
    return self;
}

- (dispatch_queue_t)queue { return _queue; }
- (NSArray<SGLocalSong *> *)songs { @synchronized (self) { return _songs; } }
- (NSArray<SGLocalAlbum *> *)albums { @synchronized (self) { return _albums; } }
- (NSArray<SGLocalArtist *> *)artists { @synchronized (self) { return _artists; } }
- (BOOL)loaded { @synchronized (self) { return _loaded; } }
- (BOOL)loading { @synchronized (self) { return _loading; } }

- (void)reload:(void (^)(void))done {
    @synchronized (self) {
        if (done) [_waiting addObject:[done copy]];
        if (_loading) {
            _again = YES;
            return;
        }
        _loading = YES;
    }
    dispatch_async(_queue, ^{
        while (YES) {
            @synchronized (self) { _again = NO; }
            [self scan];
            NSArray<void (^)(void)> *waiting = nil;
            @synchronized (self) {
                if (!_again) {
                    _loading = NO;
                    waiting = [_waiting copy];
                    [_waiting removeAllObjects];
                }
            }
            if (waiting) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    for (void (^block)(void) in waiting) block();
                });
                return;
            }
        }
    });
}

- (void)reloadIfStale {
    if (_loading) return;
    if ([NSDate date].timeIntervalSince1970 - _scannedAt < 60) return;
    [self reload:nil];
}

- (void)renamed:(NSString *)path {
    [self reload:nil];
}

- (void)scan {
    NSFileManager *manager = NSFileManager.defaultManager;
    NSString *root = SGLocalRootPath();
    NSURL *rootURL = [NSURL fileURLWithPath:root isDirectory:YES];
    NSURL *cacheURL = [NSURL fileURLWithPath:[SGLocalLibraryPath() stringByAppendingPathComponent:kLocalCacheName]];
    [manager createDirectoryAtPath:SGLocalLibraryPath() withIntermediateDirectories:YES attributes:nil error:NULL];
    NSDictionary *cache = [NSDictionary dictionaryWithContentsOfURL:cacheURL] ?: @{};
    NSMutableDictionary *next = [NSMutableDictionary dictionary];
    NSMutableArray<SGLocalSong *> *songs = [NSMutableArray array];
    NSMutableSet<NSString *> *folders = [NSMutableSet set];
    NSMutableDictionary<NSString *, NSNumber *> *folderCovers = [NSMutableDictionary dictionary];

    NSArray<NSURLResourceKey> *keys = @[ NSURLIsDirectoryKey, NSURLFileSizeKey, NSURLContentModificationDateKey ];
    NSDirectoryEnumerator<NSURL *> *walk = [manager enumeratorAtURL:rootURL includingPropertiesForKeys:keys
                                                            options:NSDirectoryEnumerationSkipsHiddenFiles
                                                       errorHandler:nil];
    for (NSURL *url in walk) {
        NSDictionary *values = [url resourceValuesForKeys:keys error:NULL];
        if ([values[NSURLIsDirectoryKey] boolValue]) {
            [folders addObject:url.path];
            continue;
        }
        if (!SGLocalAudioFile(url.path)) continue;

        NSString *path = url.path;
        NSString *relative = [path hasPrefix:[root stringByAppendingString:@"/"]]
            ? [path substringFromIndex:root.length + 1] : path.lastPathComponent;
        SGLocalSong *song = nil;
        NSString *identity = [NSString stringWithFormat:@"%llu-%.0f",
                              [values[NSURLFileSizeKey] unsignedLongLongValue],
                              [values[NSURLContentModificationDateKey] timeIntervalSince1970]];
        NSDictionary *cached = cache[path];
        if (cached && [cached[@"identity"] isEqual:identity]) {
            song = [SGLocalSong songWithDictionary:cached];
        } else {
            SGLocalTags *tags = [SGLocalTags tagsForFile:url];
            song = [SGLocalSong new];
            song.file = url;
            song.size = [values[NSURLFileSizeKey] unsignedLongLongValue];
            song.added = values[NSURLContentModificationDateKey] ?: NSDate.date;
            song.tagTitle = tags.title;
            song.tagArtist = tags.artist;
            song.tagAlbum = tags.album;
            song.albumArtist = tags.albumArtist;
            song.genre = tags.genre;
            song.year = tags.year;
            song.trackNumber = tags.trackNumber;
            song.trackCount = tags.trackCount;
            song.discNumber = tags.discNumber;
            song.duration = tags.duration;
            song.hasCover = tags.hasCover;
            song.explicitRated = tags.ratedExplicit;
            song.format = tags.format;
            song.bitRate = tags.bitRate;
            song.writable = tags.writable;
            song.URI = song.builtURI;
        }
        song.file = url;
        song.relativePath = relative;
        song.folder = [relative stringByDeletingLastPathComponent];
        song.hasFolderCover = [self hasCoverAt:url.URLByDeletingLastPathComponent.path known:folderCovers];
        next[path] = [song dictionary];
        [songs addObject:song];
    }

    // Albums and artists, from the tags, or from the folder when there are none.
    NSMutableDictionary<NSString *, NSMutableArray<SGLocalSong *> *> *albumGroups = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSMutableArray<SGLocalSong *> *> *artistGroups = [NSMutableDictionary dictionary];
    for (SGLocalSong *song in songs) {
        NSString *albumKey = [NSString stringWithFormat:@"%@\n%@", song.albumTitle, song.shelfArtist];
        if (song.untagged) albumKey = [NSString stringWithFormat:@"folder:%@", song.folder ?: @""];
        NSString *artistKey = song.shelfArtist;
        if (!artistGroups[artistKey]) artistGroups[artistKey] = [NSMutableArray array];
        [artistGroups[artistKey] addObject:song];
        if (!albumGroups[albumKey]) albumGroups[albumKey] = [NSMutableArray array];
        [albumGroups[albumKey] addObject:song];
    }

    NSMutableArray<SGLocalAlbum *> *albums = [NSMutableArray array];
    for (NSString *key in albumGroups) {
        NSArray<SGLocalSong *> *group = [albumGroups[key] sortedArrayUsingComparator:^NSComparisonResult(SGLocalSong *a, SGLocalSong *b) {
            if (a.discNumber != b.discNumber) return a.discNumber < b.discNumber ? NSOrderedAscending : NSOrderedDescending;
            if (a.trackNumber != b.trackNumber) return a.trackNumber < b.trackNumber ? NSOrderedAscending : NSOrderedDescending;
            return [a.title localizedCaseInsensitiveCompare:b.title];
        }];
        SGLocalAlbum *album = [SGLocalAlbum new];
        album.key = key;
        album.title = group.firstObject.albumTitle;
        album.artist = group.firstObject.shelfArtist;
        album.songs = group;
        album.year = 0;
        album.added = nil;
        album.duration = 0;
        for (SGLocalSong *song in group) {
            album.year = MAX(album.year, song.year);
            album.duration += song.duration;
            if (!album.added || [song.added compare:album.added] == NSOrderedAscending) album.added = song.added;
        }
        [albums addObject:album];
    }
    [albums sortUsingComparator:^NSComparisonResult(SGLocalAlbum *a, SGLocalAlbum *b) {
        return [a.title localizedCaseInsensitiveCompare:b.title];
    }];

    NSMutableArray<SGLocalArtist *> *artists = [NSMutableArray array];
    for (NSString *key in artistGroups) {
        SGLocalArtist *artist = [SGLocalArtist new];
        artist.key = key;
        artist.name = key;
        artist.songs = artistGroups[key];
        NSMutableArray *own = [NSMutableArray array];
        for (SGLocalAlbum *album in albums)
            if ([artist.songs containsObject:album.songs.firstObject]) [own addObject:album];
        artist.albums = own;
        [artists addObject:artist];
    }
    [artists sortUsingComparator:^NSComparisonResult(SGLocalArtist *a, SGLocalArtist *b) {
        return [a.name localizedCaseInsensitiveCompare:b.name];
    }];

    NSMutableDictionary *byPath = [NSMutableDictionary dictionary];
    NSMutableDictionary *byURI = [NSMutableDictionary dictionary];
    for (SGLocalSong *song in songs) {
        byPath[song.file.path] = song;
        if (song.URI.length && !byURI[song.URI]) byURI[song.URI] = song;
    }

    @synchronized (self) {
        _songs = songs;
        _albums = albums;
        _artists = artists;
        _byPath = byPath;
        _byURI = byURI;
        _loaded = YES;
        _scannedAt = [NSDate date].timeIntervalSince1970;
    }
    [next writeToURL:cacheURL atomically:YES];
}

// Whether a folder has cover art beside its songs: a cover, folder, front or album image. Asked once
// per folder and kept.
- (BOOL)hasCoverAt:(NSString *)folder known:(NSMutableDictionary<NSString *, NSNumber *> *)covers {
    if (!folder.length) return NO;
    NSNumber *known = covers[folder];
    if (known) return known.boolValue;
    BOOL found = NO;
    NSArray<NSString *> *names = @[ @"cover", @"folder", @"front", @"album", @"AlbumArt" ];
    NSArray<NSString *> *extensions = @[ @"jpg", @"jpeg", @"png" ];
    for (NSString *name in names) {
        for (NSString *extension in extensions) {
            NSString *path = [folder stringByAppendingPathComponent:[NSString stringWithFormat:@"%@.%@", name, extension]];
            if ([NSFileManager.defaultManager fileExistsAtPath:path]) { found = YES; break; }
        }
        if (found) break;
    }
    covers[folder] = @(found);
    return found;
}

- (SGLocalFolderListing *)listFolder:(NSString *)relativePath {
    NSString *folder = relativePath.length ? relativePath : @"";
    NSMutableArray<NSString *> *folders = [NSMutableArray array];
    NSMutableArray<SGLocalSong *> *songs = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (SGLocalSong *song in self.songs) {
        if (![song.folder isEqualToString:folder]) continue;
        [songs addObject:song];
    }
    for (SGLocalSong *song in self.songs) {
        NSString *path = song.folder;
        if (!path.length) continue;
        if (folder.length && ![path hasPrefix:[folder stringByAppendingString:@"/"]]) continue;
        NSString *rest = folder.length ? [path substringFromIndex:folder.length + 1] : path;
        NSString *first = [rest componentsSeparatedByString:@"/"].firstObject;
        if (first.length && ![seen containsObject:first]) {
            [seen addObject:first];
            [folders addObject:first];
        }
    }
    [folders sortUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    SGLocalFolderListing *listing = [SGLocalFolderListing new];
    listing.folders = folders;
    listing.songs = songs;
    return listing;
}

- (NSUInteger)songCountUnder:(NSString *)relativePath {
    if (!relativePath.length) return self.songs.count;
    NSUInteger count = 0;
    for (SGLocalSong *song in self.songs)
        if ([song.folder isEqualToString:relativePath] || [song.folder hasPrefix:[relativePath stringByAppendingString:@"/"]]) count++;
    return count;
}

- (SGLocalSong *)songForFile:(NSURL *)file { @synchronized (self) { return _byPath[file.path]; } }
- (SGLocalSong *)songForURI:(NSString *)URI { @synchronized (self) { return URI.length ? _byURI[URI] : nil; } }

- (NSArray<SGLocalSong *> *)songsSorted:(SGLocalSort)sort {
    NSArray<SGLocalSong *> *songs = self.songs;
    switch (sort) {
        case SGLocalSortArtist:
            return [songs sortedArrayUsingComparator:^NSComparisonResult(SGLocalSong *a, SGLocalSong *b) {
                NSComparisonResult result = [a.artist localizedCaseInsensitiveCompare:b.artist];
                if (result != NSOrderedSame) return result;
                result = [a.albumTitle localizedCaseInsensitiveCompare:b.albumTitle];
                if (result != NSOrderedSame) return result;
                if (a.discNumber != b.discNumber) return a.discNumber < b.discNumber ? NSOrderedAscending : NSOrderedDescending;
                if (a.trackNumber != b.trackNumber) return a.trackNumber < b.trackNumber ? NSOrderedAscending : NSOrderedDescending;
                return [a.title localizedCaseInsensitiveCompare:b.title];
            }];
        case SGLocalSortAlbum:
            return [songs sortedArrayUsingComparator:^NSComparisonResult(SGLocalSong *a, SGLocalSong *b) {
                NSComparisonResult result = [a.albumTitle localizedCaseInsensitiveCompare:b.albumTitle];
                if (result != NSOrderedSame) return result;
                if (a.discNumber != b.discNumber) return a.discNumber < b.discNumber ? NSOrderedAscending : NSOrderedDescending;
                if (a.trackNumber != b.trackNumber) return a.trackNumber < b.trackNumber ? NSOrderedAscending : NSOrderedDescending;
                return [a.title localizedCaseInsensitiveCompare:b.title];
            }];
        case SGLocalSortRecent:
            return [songs sortedArrayUsingComparator:^NSComparisonResult(SGLocalSong *a, SGLocalSong *b) {
                return [b.added compare:a.added];
            }];
        case SGLocalSortTitle:
        default:
            return [songs sortedArrayUsingComparator:^NSComparisonResult(SGLocalSong *a, SGLocalSong *b) {
                NSComparisonResult result = [a.title localizedCaseInsensitiveCompare:b.title];
                return result != NSOrderedSame ? result : [a.artist localizedCaseInsensitiveCompare:b.artist];
            }];
    }
}

- (NSArray<SGLocalSong *> *)songsMatching:(NSString *)query {
    if (!query.length) return self.songs;
    NSString *needle = SGLocalFolded(query);
    NSMutableArray *found = [NSMutableArray array];
    for (SGLocalSong *song in self.songs) {
        NSString *haystack = SGLocalFolded([@[ song.title, song.artist, song.albumTitle, song.genre ?: @"" ] componentsJoinedByString:@" "]);
        if ([haystack containsString:needle]) [found addObject:song];
    }
    return found;
}

- (NSArray<SGLocalAlbum *> *)albumsMatching:(NSString *)query {
    if (!query.length) return self.albums;
    NSString *needle = SGLocalFolded(query);
    NSMutableArray *found = [NSMutableArray array];
    for (SGLocalAlbum *album in self.albums) {
        NSString *haystack = SGLocalFolded([NSString stringWithFormat:@"%@ %@", album.title, album.artist]);
        if ([haystack containsString:needle]) [found addObject:album];
    }
    return found;
}

- (NSArray<SGLocalArtist *> *)artistsMatching:(NSString *)query {
    if (!query.length) return self.artists;
    NSString *needle = SGLocalFolded(query);
    NSMutableArray *found = [NSMutableArray array];
    for (SGLocalArtist *artist in self.artists)
        if ([SGLocalFolded(artist.name) containsString:needle]) [found addObject:artist];
    return found;
}
@end

#pragma mark - deferred reload

// A file changed while it played, so the scan waits until the player has moved on: one reload per
// track change, never on every state update (position included) the player reports.
@interface SGLocalDeferredReload () <SGPlayerStateObserver>
@end

@implementation SGLocalDeferredReload {
    NSString *_lastURI;
}

+ (void)start {
    static SGLocalDeferredReload *reload;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        reload = [SGLocalDeferredReload new];
        SGAddPlayerStateObserver(reload);
    });
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!SGLocalFilesDeferredOn()) return;
    NSString *URI = SGURIString(state.track.URI) ?: @"";
    if (_lastURI && ![URI isEqualToString:_lastURI]) [[SGLocalLibrary shared] reloadIfStale];
    _lastURI = URI;
}
@end
