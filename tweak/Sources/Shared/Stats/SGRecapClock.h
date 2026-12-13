// The hours of a recap as a clock: 24 spokes, longer the more was played in that hour, the peak
// hour lit in the accent.
#import <UIKit/UIKit.h>

@interface SGRecapClock : UIView

@property (nonatomic, copy) NSArray<NSNumber *> *hours;   // 24 buckets of ms
@property (nonatomic) NSInteger peak;
@property (nonatomic, strong) UIColor *accent;

- (void)sweepAfter:(NSTimeInterval)delay;

@end
