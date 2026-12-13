// A fill shape: a flat film over a backdrop, coloured from the redesign's palette by kind. The
// scrubber's played part is one (Redesigned/Player/PlayerLandscape.m).
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGRFillShape : UIView
// 0 the plain film, 1 the accent. Either falls back to a flat colour under Reduce Transparency.
- (instancetype)initWithKind:(NSInteger)kind;
// Re-reads the palette; called on a trait or artwork change, and can be asked by hand.
- (void)sgr_colors;
@end
