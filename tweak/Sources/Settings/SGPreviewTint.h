// A preview tint: a rounded plate whose gradient runs from the colour to a darker, "farther" version
// of it, with glass over it on iOS 26. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

// Its layer is a gradient: a helper with no behaviour of its own beyond that.
@interface SGRPreviewPlate : UIView
@end

@interface SGRPreviewTint : UIView
@property (nonatomic, strong) UIColor *color;
// `far` scales the second colour's brightness; `radius` rounds the plate.
- (instancetype)initWithFrame:(CGRect)frame radius:(CGFloat)radius far:(CGFloat)far;
@end
