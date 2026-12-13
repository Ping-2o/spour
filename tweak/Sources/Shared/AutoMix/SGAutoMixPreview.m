#import "SGAutoMixPreview.h"
#import "SGAMXAutoMix.h"
#import "Core/SGCore.h"

@implementation SGAutoMixPreview {
    CAGradientLayer *_light, *_shade, *_rim;
    CAShapeLayer *_rimMask, *_out, *_in, *_beats;
    CALayer *_curves;
    NSArray<NSString *> *_styleNames;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.layer.cornerRadius = 18;
        self.layer.masksToBounds = NO;

        _card = [UIView new];
        _card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
        _card.layer.cornerRadius = 18;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_card];

        _clip = [UIView new];
        _clip.layer.cornerRadius = 16;
        _clip.layer.masksToBounds = YES;
        [_card addSubview:_clip];

        _lens = [UIView new];
        _lens.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
        _lens.layer.cornerRadius = 12;
        [_clip addSubview:_lens];

        _light = [CAGradientLayer layer];
        _light.colors = @[(id)[UIColor colorWithRed:0.98 green:0.45 blue:0.55 alpha:0.5].CGColor,
                          (id)UIColor.clearColor.CGColor];
        _light.startPoint = CGPointMake(0, 0);
        _light.endPoint = CGPointMake(1, 1);
        [_clip.layer addSublayer:_light];

        _shade = [CAGradientLayer layer];
        _shade.colors = @[(id)UIColor.clearColor.CGColor,
                          (id)[UIColor colorWithRed:0.35 green:0.2 blue:0.9 alpha:0.45].CGColor];
        _shade.startPoint = CGPointMake(0, 0);
        _shade.endPoint = CGPointMake(1, 1);
        [_clip.layer addSublayer:_shade];

        _curves = [CALayer layer];
        [_clip.layer addSublayer:_curves];

        _out = [CAShapeLayer layer];
        _out.fillColor = UIColor.clearColor.CGColor;
        _out.strokeColor = [UIColor colorWithWhite:1 alpha:0.9].CGColor;
        _out.lineWidth = 1.5;
        [_clip.layer addSublayer:_out];

        _in = [CAShapeLayer layer];
        _in.fillColor = UIColor.clearColor.CGColor;
        _in.strokeColor = [UIColor colorWithRed:0.98 green:0.55 blue:0.65 alpha:1].CGColor;
        _in.lineWidth = 1.5;
        [_clip.layer addSublayer:_in];

        _beats = [CAShapeLayer layer];
        _beats.fillColor = UIColor.clearColor.CGColor;
        _beats.strokeColor = [UIColor colorWithWhite:1 alpha:0.25].CGColor;
        _beats.lineWidth = 1;
        [_clip.layer addSublayer:_beats];

        _rim = [CAGradientLayer layer];
        _rim.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.5].CGColor,
                        (id)[UIColor colorWithWhite:1 alpha:0.05].CGColor];
        _rim.startPoint = CGPointMake(0, 0);
        _rim.endPoint = CGPointMake(1, 1);
        _rimMask = [CAShapeLayer layer];
        _rimMask.fillColor = UIColor.clearColor.CGColor;
        _rimMask.strokeColor = UIColor.blackColor.CGColor;
        _rimMask.lineWidth = 1;
        _rim.mask = _rimMask;
        [_card.layer addSublayer:_rim];

        _title = [UILabel new];
        _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        _title.textColor = UIColor.whiteColor;
        _title.text = @"AutoMix";
        [self addSubview:_title];

        _subtitle = [UILabel new];
        _subtitle.font = [UIFont monospacedDigitSystemFontOfSize:11 weight:UIFontWeightMedium];
        _subtitle.textColor = [UIColor colorWithWhite:1 alpha:0.6];
        [self addSubview:_subtitle];

        _marks = @[];
        [self refresh];
    }
    return self;
}

- (void)refresh {
    _styleNames = @[@"Beat-matched", @"Crossfade", @"Blend"];
    NSInteger seconds = SGInt(SGKeyAutoMixLength, 8);
    NSInteger style = SGInt(SGKeyAutoMixStyle, 0);
    NSString *styleName = style >= 0 && style < (NSInteger)_styleNames.count ? _styleNames[style] : _styleNames[0];
    _title.text = @"AutoMix";
    _subtitle.text = [NSString stringWithFormat:@"%ld s · %@", (long)seconds, styleName];
    NSMutableArray<NSNumber *> *marks = [NSMutableArray array];
    for (double t = 0; t <= seconds; t += 0.5) [marks addObject:@(t / MAX(1, seconds))];
    _marks = marks;
    [self setNeedsLayout];
}

- (void)show:(BOOL)shown {
    _shown = shown ? 1 : 0;
    self.alpha = shown ? 1 : 0;
    if (shown) [self refresh];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    if (width <= 0 || height <= 0) return;
    _card.frame = CGRectInset(self.bounds, 0, 2);
    _clip.frame = CGRectInset(_card.bounds, 1, 1);
    _lens.frame = CGRectMake(_clip.bounds.size.width - 96, 12, 84, _clip.bounds.size.height - 24);
    _light.frame = _clip.bounds;
    _shade.frame = _clip.bounds;

    CGFloat pad = 14, bottom = 34;
    CGRect plot = CGRectMake(pad, 12, width - pad * 2, height - bottom - 12);
    UIBezierPath *out = [UIBezierPath bezierPath], *in = [UIBezierPath bezierPath], *beats = [UIBezierPath bezierPath];
    [out moveToPoint:CGPointMake(CGRectGetMinX(plot), CGRectGetMinY(plot) + 6)];
    [out addCurveToPoint:CGPointMake(CGRectGetMaxX(plot), CGRectGetMaxY(plot) - 6)
          controlPoint1:CGPointMake(CGRectGetMidX(plot), CGRectGetMinY(plot) + 6)
          controlPoint2:CGPointMake(CGRectGetMidX(plot), CGRectGetMaxY(plot) - 6)];
    [in moveToPoint:CGPointMake(CGRectGetMinX(plot), CGRectGetMaxY(plot) - 6)];
    [in addCurveToPoint:CGPointMake(CGRectGetMaxX(plot), CGRectGetMinY(plot) + 6)
         controlPoint1:CGPointMake(CGRectGetMidX(plot), CGRectGetMaxY(plot) - 6)
         controlPoint2:CGPointMake(CGRectGetMidX(plot), CGRectGetMinY(plot) + 6)];
    for (NSNumber *mark in _marks) {
        CGFloat x = CGRectGetMinX(plot) + mark.doubleValue * CGRectGetWidth(plot);
        [beats moveToPoint:CGPointMake(x, CGRectGetMaxY(plot) + 4)];
        [beats addLineToPoint:CGPointMake(x, CGRectGetMaxY(plot) + 10)];
    }
    _out.path = out.CGPath;
    _in.path = in.CGPath;
    _beats.path = beats.CGPath;
    _out.frame = _in.frame = _beats.frame = _clip.bounds;
    _rim.frame = _card.bounds;
    UIBezierPath *rim = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(_card.bounds, 0.5, 0.5) cornerRadius:18];
    _rimMask.path = rim.CGPath;
    _rimMask.frame = _card.bounds;

    _title.frame = CGRectMake(pad, height - 28, width - pad * 2, 18);
    _subtitle.frame = CGRectMake(pad, height - 16, width - pad * 2, 14);
}

@end
