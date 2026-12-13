// A page of parts laid out under one top, each part with its own height, scrolled as a whole to
// bring a focused part into view. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

@interface SGRSettingsPreviewStack : NSObject
- (instancetype)initWithPage:(UIView *)page top:(CGFloat)top;
- (void)setTop:(CGFloat)top;
// The part is added to the page; its height block is asked again on every layout.
- (void)addPart:(UIView *)part height:(CGFloat (^)(void))height;
// Focus is the part to bring into view; rest is how far the page may sit from the top, shown how
// much of it is visible, and also runs inside the same animation.
- (void)layoutFocus:(UIView *)focus rest:(CGFloat)rest shown:(CGFloat)shown animated:(BOOL)animated also:(void (^)(void))also;
@end
