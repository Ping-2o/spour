#import "Core/SGCore.h"
#import "SGSongFind.h"
#import "SongRecognition.h"

@implementation SGSongFind

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _identifier = NSUUID.UUID.UUIDString;
    _date = NSDate.date;
    _levels = @[];
    return self;
}

- (NSURL *)audioURL {
    if (!self.identifier.length) return nil;
    return [SGSongRecognitionDirectory() URLByAppendingPathComponent:
            [self.identifier stringByAppendingPathExtension:@"caf"]];
}

- (UIImage *)cover {
    if (!self.identifier.length) return nil;
    NSURL *url = [SGSongRecognitionDirectory() URLByAppendingPathComponent:
                  [self.identifier stringByAppendingPathExtension:@"jpg"]];
    NSData *data = [NSData dataWithContentsOfURL:url];
    return data.length ? [UIImage imageWithData:data] : nil;
}

- (NSDictionary *)plist {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"identifier"] = self.identifier ?: @"";
    out[@"date"] = self.date ?: NSDate.date;
    out[@"found"] = @(self.found);
    out[@"title"] = self.title ?: @"";
    out[@"artist"] = self.artist ?: @"";
    out[@"album"] = self.album ?: @"";
    out[@"spotifyTrack"] = self.spotifyTrack ?: @"";
    out[@"spotifyAlbum"] = self.spotifyAlbum ?: @"";
    out[@"matchedAt"] = @(self.matchedAt);
    out[@"listened"] = @(self.listened);
    out[@"seconds"] = @(self.seconds);
    out[@"levels"] = self.levels ?: @[];
    return out;
}

+ (instancetype)findFrom:(NSDictionary *)plist {
    if (![plist isKindOfClass:NSDictionary.class]) return nil;
    SGSongFind *find = [SGSongFind new];
    find.identifier = plist[@"identifier"];
    if (!find.identifier.length) return nil;
    id date = plist[@"date"];
    find.date = [date isKindOfClass:NSDate.class] ? date : [NSDate dateWithTimeIntervalSince1970:[date doubleValue]];
    find.found = [plist[@"found"] boolValue];
    find.title = plist[@"title"];
    find.artist = plist[@"artist"];
    find.album = plist[@"album"];
    find.spotifyTrack = plist[@"spotifyTrack"];
    find.spotifyAlbum = plist[@"spotifyAlbum"];
    find.matchedAt = [plist[@"matchedAt"] doubleValue];
    find.listened = [plist[@"listened"] doubleValue];
    find.seconds = [plist[@"seconds"] doubleValue];
    find.levels = [plist[@"levels"] isKindOfClass:NSArray.class] ? plist[@"levels"] : @[];
    return find;
}

@end
