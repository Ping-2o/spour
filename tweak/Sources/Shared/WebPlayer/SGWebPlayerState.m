// Web player: the snapshot store (SGWebPlayerState.h).
#import "SGWebPlayerState.h"
#import "WebPlayer.h"
#import "Core/SGCore.h"

@implementation SGWebPlayerSnapshot

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _title = @"", _artist = @"", _line = @"", _nextLine = @"", _mark = @"chroma.pw";
    _pastLines = @[], _nextLines = @[];
    _upNext = SGEnabled(SGKeyWebPlayerUpNext);
    return self;
}

- (double)remaining {
    return MAX(0, self.duration - self.position);
}

- (instancetype)copy {
    SGWebPlayerSnapshot *other = [SGWebPlayerSnapshot new];
    [other take:[self values]];
    other.artworkData = self.artworkData;
    other.pastLines = self.pastLines;
    other.nextLines = self.nextLines;
    return other;
}

static NSString *stringValue(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static double doubleValue(id value) {
    return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 0;
}

static BOOL boolValue(id value, BOOL fallback) {
    return [value isKindOfClass:NSNumber.class] ? [value boolValue] : fallback;
}

- (void)take:(NSDictionary *)values {
    if (![values isKindOfClass:NSDictionary.class]) return;
    NSString *text = stringValue(values[@"title"]); if (text) self.title = text;
    text = stringValue(values[@"artist"]); if (text) self.artist = text;
    text = stringValue(values[@"line"]); if (text) self.line = text;
    text = stringValue(values[@"nextLine"]); if (text) self.nextLine = text;
    text = stringValue(values[@"mark"]); if (text) self.mark = text;
    if (values[@"position"]) self.position = doubleValue(values[@"position"]);
    if (values[@"duration"]) self.duration = doubleValue(values[@"duration"]);
    if (values[@"live"]) self.live = boolValue(values[@"live"], self.live);
    if (values[@"controlled"]) self.controlled = boolValue(values[@"controlled"], self.controlled);
    if (values[@"paused"]) self.paused = boolValue(values[@"paused"], self.paused);
    if (values[@"upNext"]) self.upNext = boolValue(values[@"upNext"], self.upNext);
    NSArray *past = values[@"past"];
    if ([past isKindOfClass:NSArray.class]) self.pastLines = past;
    NSArray *next = values[@"next"];
    if ([next isKindOfClass:NSArray.class]) self.nextLines = next;
    NSString *artwork = stringValue(values[@"artwork"]);
    if (artwork.length) {
        NSData *data = [[NSData alloc] initWithBase64EncodedString:artwork
                                                          options:NSDataBase64DecodingIgnoreUnknownCharacters];
        if (data) self.artworkData = data;
    }
}

- (NSDictionary *)values {
    NSMutableDictionary *values = [NSMutableDictionary dictionaryWithDictionary:@{
        @"title": self.title ?: @"", @"artist": self.artist ?: @"",
        @"line": self.line ?: @"", @"nextLine": self.nextLine ?: @"",
        @"mark": self.mark ?: @"chroma.pw",
        @"position": @(self.position), @"duration": @(self.duration),
        @"live": @(self.live), @"controlled": @(self.controlled),
        @"paused": @(self.paused), @"upNext": @(self.upNext),
        @"past": self.pastLines ?: @[], @"next": self.nextLines ?: @[],
    }];
    if (self.artworkData) values[@"artwork"] = [self.artworkData base64EncodedStringWithOptions:0];
    return values;
}

@end

static SGWebPlayerSnapshot *sgState;

SGWebPlayerSnapshot *SGWebPlayerState(void) {
    if (!sgState) sgState = [SGWebPlayerSnapshot new];
    return sgState;
}

void SGWebPlayerSetState(SGWebPlayerSnapshot *snapshot) {
    sgState = snapshot ?: [SGWebPlayerSnapshot new];
}

void SGWebPlayerPostChange(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGWebPlayerDidChangeNotification object:nil];
}
