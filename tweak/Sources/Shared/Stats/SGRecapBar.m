#import "SGRecapBar.h"

@implementation SGRecapBar

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        _fill = UIColor.whiteColor;
        _full = [UIColor colorWithWhite:1 alpha:0.25];
    }
    return self;
}

- (void)setFraction:(double)fraction {
    _fraction = MAX(0, MIN(1, fraction));
    [self setNeedsDisplay];
}

- (void)setFill:(UIColor *)fill {
    _fill = fill;
    [self setNeedsDisplay];
}

- (void)setFull:(UIColor *)full {
    _full = full;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGFloat height = MIN(CGRectGetHeight(rect), 8);
    CGRect rail = CGRectMake(0, (CGRectGetHeight(rect) - height) / 2, CGRectGetWidth(rect), height);
    UIBezierPath *back = [UIBezierPath bezierPathWithRoundedRect:rail cornerRadius:height / 2];
    [self.full setFill];
    [back fill];
    if (self.fraction <= 0) return;
    CGRect part = rail;
    part.size.width = MAX(height, CGRectGetWidth(rail) * self.fraction);
    UIBezierPath *front = [UIBezierPath bezierPathWithRoundedRect:part cornerRadius:height / 2];
    [self.fill setFill];
    [front fill];
}

- (void)growAfter:(NSTimeInterval)delay {
    [self setNeedsDisplay];
    if (delay <= 0) return;
    [UIView transitionWithView:self duration:delay options:UIViewAnimationOptionTransitionCrossDissolve animations:^{
        [self setNeedsDisplay];
    } completion:nil];
}

@end
