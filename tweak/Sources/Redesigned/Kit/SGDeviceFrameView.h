// The frame a look preview sits in: a rounded screen with a ring around it, an optional drop shadow,
// and selected/pressed states the preview animates. Ported from Chroma's SGDeviceFrameView
// (01-core-dylib-members.md); the subclasses draw the phone, the iPod and the bar's own frame.
#import <UIKit/UIKit.h>

@interface SGDeviceFrameView : UIView
@property (nonatomic, strong) UIView *screen;
@property (nonatomic) BOOL selected;
@property (nonatomic) CGFloat ringWidth;
@property (nonatomic) CGFloat ringGap;
@property (nonatomic) BOOL shadowed;
@property (nonatomic) BOOL pressed;
// The corner radius of the device; subclasses give theirs.
- (CGFloat)deviceRadius;
- (void)showShadow:(BOOL)shadow;
- (void)setSelected:(BOOL)selected animated:(BOOL)animated;
- (void)setPressed:(BOOL)pressed animated:(BOOL)animated;
@end
