#import "SGStatsPlay.h"

static NSString *stringOf(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static int64_t integerOf(id value) {
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value longLongValue];
    if ([value isKindOfClass:NSString.class]) return [(NSString *)value longLongValue];
    return 0;
}

@implementation SGStatsPlay

- (int64_t)thresholdMs {
    if (self.durationMs <= 0) return 30000;
    return MIN((int64_t)30000, self.durationMs / 2);
}

- (BOOL)qualifies {
    return self.listenedMs >= self.thresholdMs;
}

- (NSString *)artistName {
    id first = self.artists.firstObject;
    NSString *name = [first isKindOfClass:NSDictionary.class] ? stringOf(((NSDictionary *)first)[SGStatsArtistName]) : nil;
    return name.length ? name : nil;
}

- (NSString *)artistsJSON {
    if (!self.artists.count) return nil;
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (id artist in self.artists) {
        if (![artist isKindOfClass:NSDictionary.class]) continue;
        NSString *name = stringOf(((NSDictionary *)artist)[SGStatsArtistName]);
        if (name.length) [names addObject:name];
    }
    NSData *data = [NSJSONSerialization dataWithJSONObject:names options:0 error:nil];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
}

- (NSDictionary *)dictionary {
    NSMutableDictionary *play = [NSMutableDictionary dictionary];
    play[@"track"] = self.track ?: @"";
    if (self.title.length) play[@"title"] = self.title;
    if (self.album.length) play[@"album"] = self.album;
    if (self.albumURI.length) play[@"albumUri"] = self.albumURI;
    if (self.artwork.length) play[@"artwork"] = self.artwork;
    if (self.context.length) play[@"context"] = self.context;
    if (self.playback.length) play[@"playback"] = self.playback;
    if (self.artists.count) play[@"artists"] = self.artists;
    play[@"started"] = @(self.started);
    play[@"zone"] = @(self.zone);
    play[@"durationMs"] = @(self.durationMs);
    play[@"ms"] = @(self.listenedMs);
    play[@"kind"] = @(self.kind);
    play[@"local"] = @(self.local);
    play[@"source"] = @(self.source);
    if (self.importKey.length) play[@"importKey"] = self.importKey;
    return play;
}

+ (instancetype)playWithDictionary:(NSDictionary *)play {
    SGStatsPlay *value = [SGStatsPlay new];
    value.track = stringOf(play[@"track"]);
    value.title = stringOf(play[@"title"]);
    value.album = stringOf(play[@"album"]);
    value.albumURI = stringOf(play[@"albumUri"]) ?: stringOf(play[@"albumURI"]);
    value.artwork = stringOf(play[@"artwork"]);
    value.context = stringOf(play[@"context"]);
    value.playback = stringOf(play[@"playback"]);
    NSArray *artists = play[@"artists"];
    value.artists = [artists isKindOfClass:NSArray.class] ? artists : nil;
    value.started = integerOf(play[@"started"]);
    value.zone = integerOf(play[@"zone"]);
    value.durationMs = integerOf(play[@"durationMs"]);
    value.listenedMs = integerOf(play[@"ms"]) ?: integerOf(play[@"listenedMs"]);
    value.kind = integerOf(play[@"kind"]);
    value.local = [play[@"local"] boolValue];
    value.source = integerOf(play[@"source"]);
    value.importKey = stringOf(play[@"importKey"]);
    return value;
}

@end
