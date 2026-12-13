#import "SGSongWaveTile.h"

@implementation SGSongWaveTile

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.contentMode = UIViewContentModeRedraw;
    self.opaque = NO;
    _progress = -4;
    return self;
}

- (void)setLevels:(NSArray<NSNumber *> *)levels {
    _levels = levels.copy;
    [self setNeedsDisplay];
}

- (void)setProgress:(double)progress {
    if (_progress == progress) return;
    _progress = progress;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGFloat width = CGRectGetWidth(rect);
    CGFloat height = CGRectGetHeight(rect);
    CGFloat mid = height / 2;
    CGFloat tallest = MAX(0, height - 20);
    NSUInteger count = self.levels.count;
    if (!count || width <= 0 || tallest <= 0) return;

    CGFloat step = width / count;
    CGFloat barWidth = MAX(1, step - 1);
    for (NSUInteger i = 0; i < count; i++) {
        CGFloat level = MIN(1, MAX(0, self.levels[i].doubleValue));
        CGFloat bar = MAX(2, level * tallest);
        CGRect frame = CGRectMake(i * step, mid - bar / 2, barWidth, bar);
        BOOL played = count > 1 && (double)i / (double)count <= self.progress;
        [(played ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.25]) setFill];
        UIRectFill(frame);
    }
}

@end
