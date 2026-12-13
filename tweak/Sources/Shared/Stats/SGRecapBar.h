// A horizontal bar of a recap card: a faint rail and the part of it that filled, growing in after
// the card is shown.
#import <UIKit/UIKit.h>

@interface SGRecapBar : UIView

@property (nonatomic) double fraction;      // 0...1
@property (nonatomic, strong) UIColor *fill;
@property (nonatomic, strong) UIColor *full;

- (void)growAfter:(NSTimeInterval)delay;

@end
