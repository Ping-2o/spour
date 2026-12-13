// The look one lyrics shader is drawn with, as values rather than preferences: the text size, the
// spacing, how the pronunciation and translation are scaled, how much the unsung lines are blurred
// and dimmed, how brightly the sung ones glow, the colours, the order of the parts and whether it
// sweeps estimated words or lays out a landscape. A shader keeps one per width and style; copying it
// is cheap and `layoutKey` says when a measured song still fits.
#import <UIKit/UIKit.h>

@interface SGLyricsShaderLook : NSObject <NSCopying>
@property (nonatomic) double textSize, spacing, otherScale, backing, blur, dim, glow;
@property (nonatomic, strong) UIColor *sung, *unsung, *accent;
@property (nonatomic, copy) NSArray<NSNumber *> *order;   // SGLyrPart values, in the order set out
@property (nonatomic) BOOL sweepsEstimates, landscape;
// Everything that changes where a line's words go, so a measure keyed by it is only reused when it
// still holds.
- (NSString *)layoutKey;
@end
