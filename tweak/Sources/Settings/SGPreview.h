// The base of a live settings preview: a scaled 402pt-wide screen that watches a list of defaults
// keys and flashes a ring when one of them changes. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

@interface SGRSettingsPreview : UIView
@property (nonatomic, readonly) UIView *screen;
@property (nonatomic, readonly) CGFloat shownScreenHeight;
@property (nonatomic) CGFloat pinFocus;
@property (nonatomic, readonly) UIView *ring;
@property (nonatomic, readonly) NSUInteger ringTurn;
- (instancetype)initWithCardHeight:(CGFloat)cardHeight screenHeight:(CGFloat)screenHeight background:(UIColor *)background;
- (CGFloat)scale;
// `changed` runs with the key whose value changed (the last one, when several did at once).
- (void)watchKeys:(NSArray<NSString *> *)keys changed:(void (^)(NSString *key))changed;
- (void)ringSoon:(void (^)(void))ringSoon in:(NSTimeInterval)seconds;
@end
