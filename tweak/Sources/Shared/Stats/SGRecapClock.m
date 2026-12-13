#import "SGRecapClock.h"

@implementation SGRecapClock

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        _accent = UIColor.whiteColor;
        _hours = @[];
        _peak = -1;
    }
    return self;
}

- (void)setHours:(NSArray<NSNumber *> *)hours {
    _hours = [hours copy];
    _peak = -1;
    int64_t best = 0;
    for (NSInteger i = 0; i < (NSInteger)_hours.count; i++) {
        if (_hours[(NSUInteger)i].longLongValue > best) { best = _hours[(NSUInteger)i].longLongValue; _peak = i; }
    }
    [self setNeedsDisplay];
}

- (void)setAccent:(UIColor *)accent {
    _accent = accent;
    [self setNeedsDisplay];
}

- (void)sweepAfter:(NSTimeInterval)delay {
    [UIView transitionWithView:self duration:MAX(0.2, delay) options:UIViewAnimationOptionTransitionCrossDissolve animations:^{
        [self setNeedsDisplay];
    } completion:nil];
}

- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGPoint center = CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect));
    CGFloat radius = MIN(CGRectGetWidth(rect), CGRectGetHeight(rect)) / 2 - 4;
    CGFloat inner = radius * 0.45;
    int64_t most = 1;
    for (NSNumber *hour in self.hours) most = MAX(most, hour.longLongValue);

    [self.accent setStroke];
    for (NSInteger hour = 0; hour < 24 && hour < (NSInteger)self.hours.count; hour++) {
        double share = (double)self.hours[(NSUInteger)hour].longLongValue / (double)most;
        CGFloat length = inner + (radius - inner) * share;
        CGFloat angle = (CGFloat)(hour + 0.5) / 24.0 * 2 * M_PI - M_PI_2;
        CGPoint from = CGPointMake(center.x + cos(angle) * inner, center.y + sin(angle) * inner);
        CGPoint to = CGPointMake(center.x + cos(angle) * length, center.y + sin(angle) * length);
        CGContextSetLineWidth(context, hour == self.peak ? 4 : 2);
        CGContextSetAlpha(context, hour == self.peak ? 1 : 0.45);
        CGContextMoveToPoint(context, from.x, from.y);
        CGContextAddLineToPoint(context, to.x, to.y);
        CGContextStrokePath(context);
    }
    CGContextSetAlpha(context, 1);
    CGContextSetLineWidth(context, 1);
    CGContextStrokeEllipseInRect(context, CGRectMake(center.x - inner, center.y - inner, inner * 2, inner * 2));
}

@end
