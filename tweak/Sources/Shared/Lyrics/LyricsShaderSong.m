// The shader's song and its entries (LyricsShaderSong.h).
#import "LyricsShaderSong.h"
#import "LyricsDocument.h"
#import "LyricsTextures.h"

@implementation SGLyricsShaderEntry
@end

@implementation SGLyricsShaderSong

- (instancetype)initWithLines:(NSArray<SGKaraokeLine *> *)lines track:(id)track {
    if (!(self = [super init])) return nil;
    _source = [lines copy];
    _lines = [NSMapTable strongToStrongObjectsMapTable];
    _breaks = [NSMapTable strongToStrongObjectsMapTable];
    NSString *uri = [track isKindOfClass:NSString.class] ? track : nil;
    if (!uri && [track respondsToSelector:NSSelectorFromString(@"URI")]) uri = [track valueForKey:@"URI"];
    _uri = [uri copy];

    NSMutableArray<SGLyricsShaderEntry *> *entries = [NSMutableArray arrayWithCapacity:lines.count];
    BOOL wordsTimed = NO;
    NSInteger breakIndex = 0;
    for (NSUInteger index = 0; index < lines.count; index++) {
        SGKaraokeLine *line = lines[index];
        SGLyricsShaderEntry *entry = [SGLyricsShaderEntry new];
        entry.line = line;
        entry.song = self;
        entry.lineIndex = (NSInteger)index;
        entry.index = (NSInteger)entries.count;
        NSString *plain = SGKaraokeLineText(line);
        entry.isBreak = plain.length == 0 || [plain isEqualToString:@"♪"];
        SGLyrTiming timing = {0};
        timing.start = line.start / 1000.0;
        timing.end = line.end / 1000.0;
        timing.sungEnd = SGKaraokeSungEnd(line) / 1000.0;
        timing.nextStart = index + 1 < lines.count ? lines[index + 1].start / 1000.0 : timing.end;
        timing.prevEnd = index > 0 ? lines[index - 1].end / 1000.0 : 0;
        timing.index = index;
        timing.kind = line.timing;
        timing.seed = (index % 8) / 8.0;
        timing.side = line.align;
        entry.timing = timing;
        if (line.timing == SGKaraokeTimingWords) wordsTimed = YES;
        [entries addObject:entry];
        if (entry.isBreak) [_breaks setObject:entry forKey:@(breakIndex++)];
        else [_lines setObject:entry forKey:@(index)];
    }
    _entries = entries;
    _wordsTimed = wordsTimed;
    return self;
}

- (SGLyricsShaderEntry *)entryFor:(NSInteger)index isBreak:(BOOL)isBreak {
    return isBreak ? [_breaks objectForKey:@(index)] : [_lines objectForKey:@(index)];
}

@end
