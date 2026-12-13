#import "SGRecapCounter.h"
#import <QuartzCore/QuartzCore.h>

@interface SGRecapCounter ()
@property (nonatomic) int64_t target;
@property (nonatomic) int64_t shown;
@property (nonatomic) NSTimeInterval beganAt;
@property (nonatomic) NSTimeInterval lasting;
@property (nonatomic, strong) NSTimer *timer;
@end

@implementation SGRecapCounter

- (NSString *)textFor:(int64_t)value {
    if (self.formatter) return self.formatter(value);
    return [NSString stringWithFormat:@"%lld", value];
}

- (void)countTo:(int64_t)value after:(NSTimeInterval)delay duration:(NSTimeInterval)duration {
    self.target = value;
    self.shown = 0;
    self.lasting = MAX(0.2, duration);
    self.text = [self textFor:0];
    [self.timer invalidate];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(0, delay) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        self.beganAt = CACurrentMediaTime();
        self.timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
    });
}

- (void)tick:(NSTimer *)timer {
    NSTimeInterval elapsed = CACurrentMediaTime() - self.beganAt;
    double share = MIN(1, elapsed / self.lasting);
    int64_t value = (int64_t)llround((double)self.target * share);
    if (value != self.shown) {
        self.shown = value;
        self.text = [self textFor:value];
    }
    if (share >= 1) {
        [timer invalidate];
        self.timer = nil;
    }
}

@end
