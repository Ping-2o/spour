// The shader's measure of a song (LyricsShaderMeasure.h): each line laid out once and kept.
#import "LyricsShaderMeasure.h"
#import "LyricsDocument.h"

@implementation SGLyricsShaderMeasure {
    NSCache<NSString *, SGLyrBox *> *_boxes;
    BOOL _estimates;
}

- (instancetype)initWithTypesetter:(SGLyrTypesetter *)typesetter spacing:(double)spacing sweeps:(BOOL)sweeps {
    if (!(self = [super init])) return nil;
    static NSUInteger counter;
    _typesetter = typesetter;
    _serial = ++counter;
    _estimates = sweeps;
    _gap = MAX(0, spacing) * typesetter.em;
    _key = [typesetter.key stringByAppendingFormat:@"|%.2f|%d", spacing, sweeps];
    _boxes = [NSCache new];
    _boxes.countLimit = 512;
    return self;
}

- (double)breakHeight { return self.typesetter.breakHeight; }

// A line is cached by its own hash: two lines with the same words and times lay out the same, so a
// collision only costs a wrong cache hit within one measure, never across songs.
- (SGLyrBox *)boxOfLine:(SGKaraokeLine *)line {
    if (!line) return nil;
    NSString *key = [NSString stringWithFormat:@"%lu", (unsigned long)line.hash];
    SGLyrBox *box = [_boxes objectForKey:key];
    if (box) return box;
    SGLyrText *text = SGLyrTextsFromKaraokeLines(@[line]).firstObject;
    if (!text) return nil;
    box = [self.typesetter boxFor:text];
    if (box) [_boxes setObject:box forKey:key cost:(NSUInteger)MAX(1, box.height)];
    return box;
}

- (SGLyrBox *)breakFrom:(double)start to:(double)end side:(BOOL)side {
    SGLyrText *text = [SGLyrText new];
    text.isBreak = YES;
    text.start = start;
    text.end = end;
    text.side = side;
    return [self.typesetter boxFor:text];
}

- (double)heightOfLine:(SGKaraokeLine *)line {
    return [self boxOfLine:line].height;
}

@end
