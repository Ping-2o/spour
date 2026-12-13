// A row of sample covers, for the cover and look pickers: each sample drawn in its rounded slot, a
// stand-in with a note glyph while its picture is not in yet. Ported from Chroma's SGSampleCoverView
// (01-core-dylib-members.md); the sample objects answer to UIImage, NSURL or an image name, and a
// sample that is none of those keeps its stand-in.
#import <UIKit/UIKit.h>

@interface SGSampleCoverView : UIView
@property (nonatomic, copy) NSArray *samples;
- (instancetype)initWithSamples:(NSArray *)samples frame:(CGRect)frame radius:(CGFloat)radius;
- (void)fillAnimated:(BOOL)animated;
@end
