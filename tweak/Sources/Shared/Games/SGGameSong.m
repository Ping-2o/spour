// The songs the games are made from, the deck that deals them, and the small value objects a pane
// passes around. Every field of a song is read off whatever Spotify handed over -- a track model, a
// dictionary of its JSON, a list cell's item -- by asking for the names in turn and taking the first
// that answers, because none of it is public API.
#import "Shared/Games/SGGames.h"
#import <objc/message.h>

#pragma mark - the games themselves

NSString *SGGameName(SGGameKind kind) {
    switch (kind) {
        case SGGameKindCover: return @"Cover";
        case SGGameKindPuzzle: return @"Puzzle";
        case SGGameKindPairs: return @"Pairs";
        case SGGameKindYears: return @"Years";
        case SGGameKindLyric: return @"Lyric";
        case SGGameKindSnippet: return @"Snippet";
    }
    return @"Game";
}

NSString *SGGameSymbol(SGGameKind kind) {
    switch (kind) {
        case SGGameKindCover: return @"photo.on.rectangle.angled";
        case SGGameKindPuzzle: return @"puzzlepiece.extension.fill";
        case SGGameKindPairs: return @"rectangle.on.rectangle";
        case SGGameKindYears: return @"calendar";
        case SGGameKindLyric: return @"text.quote";
        case SGGameKindSnippet: return @"waveform";
    }
    return @"gamecontroller.fill";
}

NSString *SGGameLine(SGGameKind kind) {
    switch (kind) {
        case SGGameKindCover: return @"Guess the song from its cover.";
        case SGGameKindPuzzle: return @"Slide the cover back together.";
        case SGGameKindPairs: return @"Find the matching covers.";
        case SGGameKindYears: return @"Put the songs in the year they came out.";
        case SGGameKindLyric: return @"Finish the line.";
        case SGGameKindSnippet: return @"Name the song from a clip.";
    }
    return @"A game from this playlist.";
}

NSInteger SGGameRounds(SGGameKind kind) {
    switch (kind) {
        case SGGameKindPuzzle:
        case SGGameKindPairs:
        case SGGameKindYears: return 1;
        default: return 10;
    }
}

NSInteger SGGameMaximumScore(SGGameKind kind) {
    switch (kind) {
        case SGGameKindPuzzle: return 100;
        case SGGameKindPairs: return 0;
        case SGGameKindYears: return 100;
        default: return SGGameRounds(kind) * 100;
    }
}

BOOL SGGameLowerIsBetter(SGGameKind kind) {
    return kind == SGGameKindPairs;
}

#pragma mark - reading Spotify's objects

static id SGAsk(id object, NSString *name) {
    if (!object) return nil;
    if ([object isKindOfClass:NSDictionary.class]) {
        id value = ((NSDictionary *)object)[name];
        return value == NSNull.null ? nil : value;
    }
    SEL selector = NSSelectorFromString(name);
    if (![object respondsToSelector:selector]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(object, selector);
}

static id SGAskAny(id object, NSArray<NSString *> *names) {
    for (NSString *name in names) {
        id value = SGAsk(object, name);
        if (value && value != NSNull.null) return value;
    }
    return nil;
}

static NSString *SGString(id object, NSArray<NSString *> *names) {
    id value = SGAskAny(object, names);
    if ([value isKindOfClass:NSString.class]) return value;
    if ([value isKindOfClass:NSURL.class]) return [(NSURL *)value absoluteString];
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value stringValue];
    // An Encore label or an attributed string around the text.
    if ([value respondsToSelector:@selector(string)]) {
        id string = ((id (*)(id, SEL))objc_msgSend)(value, @selector(string));
        if ([string isKindOfClass:NSString.class]) return string;
    }
    return nil;
}

static NSInteger SGInt(id object, NSArray<NSString *> *names) {
    id value = SGAskAny(object, names);
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value integerValue];
    if ([value isKindOfClass:NSString.class]) return [(NSString *)value integerValue];
    return 0;
}

static NSURL *SGURL(id object, NSArray<NSString *> *names) {
    id value = SGAskAny(object, names);
    if ([value isKindOfClass:NSURL.class]) return value;
    if ([value isKindOfClass:NSString.class] && [(NSString *)value length]) return [NSURL URLWithString:value];
    // Spotify wraps artwork in an image object with a url.
    if (value && [value respondsToSelector:NSSelectorFromString(@"url")]) {
        id url = SGAsk(value, @"url");
        if ([url isKindOfClass:NSURL.class]) return url;
        if ([url isKindOfClass:NSString.class]) return [NSURL URLWithString:url];
    }
    return nil;
}

static NSArray<NSString *> *SGArtists(id object) {
    id value = SGAskAny(object, @[@"artists", @"artistNames", @"artist"]);
    if ([value isKindOfClass:NSArray.class]) {
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (id artist in value) {
            if ([artist isKindOfClass:NSString.class]) [names addObject:artist];
            else {
                NSString *name = SGString(artist, @[@"name", @"title"]);
                if (name.length) [names addObject:name];
            }
        }
        if (names.count) return names;
    }
    NSString *single = SGString(value, @[@"name", @"title"]) ?: ([value isKindOfClass:NSString.class] ? value : nil);
    return single.length ? @[single] : @[];
}

static NSString *SGTrackID(NSString *uri) {
    if (![uri hasPrefix:@"spotify:track:"]) return nil;
    return [uri substringFromIndex:@"spotify:track:".length];
}

@implementation SGGameSong

+ (instancetype)songWithModel:(id)model {
    if (!model) return nil;
    SGGameSong *song = [SGGameSong new];
    song.uri = SGString(model, @[@"uri", @"trackURI", @"trackUri"]);
    song.title = SGString(model, @[@"title", @"name", @"trackName"]);
    song.albumName = SGString(model, @[@"albumName", @"album"]);
    song.albumURI = SGString(model, @[@"albumURI", @"albumUri"]);
    song.isrc = SGString(model, @[@"isrc"]);
    song.previewID = SGString(model, @[@"previewID", @"previewId"]);
    song.previewURL = SGURL(model, @[@"previewURL", @"previewUrl", @"audioPreviewURL"]);
    song.artists = SGArtists(model);
    song.coverURL = SGURL(model, @[@"coverURL", @"imageURL", @"artworkURL", @"albumArtURL"]);
    song.durationMs = SGInt(model, @[@"durationMs", @"duration", @"length"]);
    song.year = SGInt(model, @[@"year", @"releaseYear"]);
    // A track with no title is not a song a game can ask about.
    if (!song.title.length) return nil;
    return song;
}

- (NSString *)artistLine {
    return [self.artists componentsJoinedByString:@", "];
}

- (NSString *)trackID {
    return SGTrackID(self.uri);
}

@end

@implementation SGGameDeck

- (SGGameSong *)pick:(NSUInteger)index from:(NSArray<SGGameSong *> *)songs {
    if (!songs.count) return nil;
    return songs[index % songs.count];
}

- (NSArray<SGGameSong *> *)decoysFor:(SGGameSong *)song count:(NSUInteger)count {
    if (!song || !count) return @[];
    NSMutableArray<SGGameSong *> *others = [NSMutableArray array];
    for (SGGameSong *candidate in self.songs) {
        if (candidate == song) continue;
        if (song.uri.length && [candidate.uri isEqualToString:song.uri]) continue;
        if (song.title.length && [candidate.title isEqualToString:song.title]) continue;
        [others addObject:candidate];
    }
    [others sortUsingComparator:^NSComparisonResult(SGGameSong *a, SGGameSong *b) {
        NSUInteger la = a.title.length, lb = b.title.length, want = song.title.length;
        NSUInteger da = la > want ? la - want : want - la, db = lb > want ? lb - want : want - lb;
        return da < db ? NSOrderedAscending : (da > db ? NSOrderedDescending : NSOrderedSame);
    }];
    return others.count > count ? [others subarrayWithRange:NSMakeRange(0, count)] : others;
}

@end

@implementation SGGameLyricLine
@end

@implementation SGGameStat
+ (instancetype)statWithArt:(NSString *)art title:(NSString *)title value:(NSString *)value {
    SGGameStat *stat = [SGGameStat new];
    stat.art = art;
    stat.title = title;
    stat.value = value;
    return stat;
}
@end

@implementation SGGameClip
@end

@implementation SGGameMusicSnapshot
@end
