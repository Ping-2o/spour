// A number that rolls: one label per character, the changed characters sliding out as the new ones
// slide in. Ported from Chroma's SGRDigitRoll (01-core-dylib-members.md); it is a plain reusable
// control, which is why it lives in the Kit.
#import <UIKit/UIKit.h>

@interface SGRDigitRoll : UIView
@property (nonatomic) NSTextAlignment alignment;
// The slot at an index, or nil when the text is shorter.
- (UILabel *)slotFor:(NSUInteger)index;
// The frame of every character at the current font, in this view's coordinates.
- (NSArray<NSValue *> *)framesFor:(NSString *)text;
- (void)showText:(NSString *)text font:(UIFont *)font color:(UIColor *)color animated:(BOOL)animated;
@end
