// Small pieces of the redesign's tab bar: the soft blur under it and a copy of its fade. Ported
// from Chroma's SGRTabBarBlur and SGRTabBarFadeCopy (01-core-dylib-members.md); both are gradient
// layer views, told apart by what the owner does with them.
#import <UIKit/UIKit.h>

// A vertical alpha ramp used as a blur's mask: opaque at the bar, fading out over `rampHeight`.
@interface SGRTabBarBlur : UIView
@property (nonatomic) CGFloat rampHeight;
@end

// A copy of the fade under the bar, for a page or a preview that draws it itself.
@interface SGRTabBarFadeCopy : UIView
@end
