#import "SGRecapMotion.h"

@interface SGRecapMotion ()
@property (nonatomic, copy) void (^runBlock)(void);
@end

@implementation SGRecapMotion

- (void)from:(UIView *)view delay:(NSTimeInterval)delay duration:(NSTimeInterval)duration damping:(CGFloat)damping hidden:(BOOL)hidden {
    if (!view) return;
    view.alpha = 0;
    view.transform = CGAffineTransformMakeTranslation(0, hidden ? 24 : 12);
    [UIView animateWithDuration:duration delay:delay usingSpringWithDamping:MAX(0.05, damping) initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        view.alpha = 1;
        view.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)rise:(UIView *)view delay:(NSTimeInterval)delay {
    if (!view) return;
    view.alpha = 0;
    view.transform = CGAffineTransformMakeTranslation(0, 18);
    [UIView animateWithDuration:0.6 delay:delay usingSpringWithDamping:0.85 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        view.alpha = 1;
        view.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)pop:(UIView *)view delay:(NSTimeInterval)delay {
    if (!view) return;
    view.alpha = 0;
    view.transform = CGAffineTransformMakeScale(0.9, 0.9);
    [UIView animateWithDuration:0.55 delay:delay usingSpringWithDamping:0.7 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        view.alpha = 1;
        view.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)fade:(UIView *)view delay:(NSTimeInterval)delay {
    if (!view) return;
    view.alpha = 0;
    [UIView animateWithDuration:0.5 delay:delay options:UIViewAnimationOptionAllowUserInteraction animations:^{
        view.alpha = 1;
    } completion:nil];
}

- (void)after:(NSTimeInterval)delay run:(void (^)(void))run {
    self.runBlock = run;
    if (delay <= 0) { [self run]; return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self run];
    });
}

- (void)run {
    void (^block)(void) = self.runBlock;
    self.runBlock = nil;
    if (block) block();
}

@end
