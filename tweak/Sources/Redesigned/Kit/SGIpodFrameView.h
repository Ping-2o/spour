// An iPod in the preview: a small rounded body with a lit glass face and a wheel's shade under it.
// Ported from Chroma's SGIpodFrameView (01-core-dylib-members.md).
#import "SGDeviceFrameView.h"

@interface SGIpodFrameView : SGDeviceFrameView
@property (nonatomic, strong) UIColor *body;
@property (nonatomic) BOOL lit;
- (void)setLit:(BOOL)lit animated:(BOOL)animated;
@end
