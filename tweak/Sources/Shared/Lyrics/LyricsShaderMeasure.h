// Measures a song's lines for a shader at one width: the box each line lays out to, cached by the
// line, the height a break takes and the gap between lines. One measure belongs to one typesetter
// (one width, one style), and `key` says which, so a view rebuilds it only when the layout changed.
#import "LyricsDocument.h"
#import "Lyrics.h"

@class SGLyrTypesetter;

@interface SGLyricsShaderMeasure : NSObject
@property (nonatomic, readonly) SGLyrTypesetter *typesetter;
@property (nonatomic, readonly) NSUInteger serial;
@property (nonatomic, readonly) NSString *key;
@property (nonatomic, readonly) double breakHeight, gap;
// `spacing` is the gap between lines as a share of the em; `sweeps` is whether words timed only by
// the line are swept, kept in the key so a measure is not shared between the two.
- (instancetype)initWithTypesetter:(SGLyrTypesetter *)typesetter spacing:(double)spacing sweeps:(BOOL)sweeps;
- (SGLyrBox *)boxOfLine:(SGKaraokeLine *)line;
- (SGLyrBox *)breakFrom:(double)start to:(double)end side:(BOOL)side;
- (double)heightOfLine:(SGKaraokeLine *)line;
@end
