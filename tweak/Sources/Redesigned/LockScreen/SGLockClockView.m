// See SGLockClockView.h.
#import "Core/SGCore.h"
#import "SGLockClockView.h"

@implementation SGLockClockView {
    UILabel *_date;
    UILabel *_clockText;
    UIView *_clockHost;
    CAGradientLayer *_clockFill;
    BOOL _dateHidden;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        _clockHost = [UIView new];
        [self addSubview:_clockHost];
        _clockText = [UILabel new];
        _clockText.textAlignment = NSTextAlignmentCenter;
        _clockText.font = [UIFont systemFontOfSize:72 weight:UIFontWeightSemibold];
        _clockText.adjustsFontSizeToFitWidth = YES;
        _clockText.minimumScaleFactor = 0.4;
        [_clockHost addSubview:_clockText];
        _clockFill = [CAGradientLayer layer];
        _clockFill.colors = @[(__bridge id)UIColor.whiteColor.CGColor, (__bridge id)[UIColor colorWithWhite:1 alpha:0.55].CGColor];
        _clockFill.startPoint = CGPointMake(0.5, 0);
        _clockFill.endPoint = CGPointMake(0.5, 1);
        _clockText.layer.mask = _clockFill;
        _date = [UILabel new];
        _date.textAlignment = NSTextAlignmentCenter;
        _date.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        _date.textColor = [UIColor colorWithWhite:1 alpha:0.85];
        [self addSubview:_date];
        [self refresh];
    }
    return self;
}

- (double)scale {
    return MAX(0.4, self.bounds.size.width / 390.0);
}

- (double)clockBottom {
    return CGRectGetMaxY(_clockHost.frame);
}

- (void)refresh {
    static NSDateFormatter *time, *date;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        time = [NSDateFormatter new];
        time.dateFormat = @"h:mm";
        date = [NSDateFormatter new];
        date.dateFormat = @"EEEE, MMMM d";
    });
    NSDate *now = [NSDate date];
    _clockText.text = [time stringFromDate:now];
    _date.text = [date stringFromDate:now];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    double scale = self.scale;
    CGFloat width = self.bounds.size.width;
    CGFloat clockSize = 72 * scale;
    _clockText.font = [UIFont systemFontOfSize:clockSize weight:UIFontWeightSemibold];
    CGFloat textHeight = _clockText.font.lineHeight;
    _clockHost.frame = CGRectMake(0, 4 * scale, width, textHeight);
    _clockText.frame = _clockHost.bounds;
    _clockFill.frame = _clockText.bounds;
    _date.font = [UIFont systemFontOfSize:15 * scale weight:UIFontWeightMedium];
    _date.frame = CGRectMake(0, CGRectGetMaxY(_clockHost.frame) + 2 * scale, width, _date.font.lineHeight);
    _date.hidden = _dateHidden;
}

- (void)setDateHidden:(BOOL)hidden {
    _dateHidden = hidden;
    _date.hidden = hidden;
    [self setNeedsLayout];
}

- (BOOL)dateHidden {
    return _dateHidden;
}

@end
