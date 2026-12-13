// See SGLockStylePreviewView.h.
#import "Core/SGCore.h"
#import "Shared/LockScreen/SGLockStyle.h"
#import "SGLockStylePreviewView.h"

@implementation SGLockStylePreviewView {
    UIView *_phone;
    UIView *_stage;
    UIImageView *_card;
    UIImageView *_under;
    UIVisualEffectView *_ramp;
    UILabel *_time;
    CAGradientLayer *_fade;
    NSString *_cardShown;
    BOOL _asked;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;

        _phone = [UIView new];
        _phone.backgroundColor = UIColor.blackColor;
        _phone.layer.cornerRadius = 44;
        _phone.layer.cornerCurve = kCACornerCurveContinuous;
        _phone.layer.borderWidth = 2;
        _phone.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.16].CGColor;
        _phone.clipsToBounds = YES;
        _phone.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
        [self addSubview:_phone];

        _stage = [UIView new];
        _stage.layer.cornerRadius = 42;
        _stage.layer.cornerCurve = kCACornerCurveContinuous;
        _stage.clipsToBounds = YES;
        [_phone addSubview:_stage];

        CAGradientLayer *wallpaper = [CAGradientLayer layer];
        wallpaper.colors = @[(__bridge id)[UIColor colorWithRed:0.10 green:0.10 blue:0.16 alpha:1].CGColor,
                             (__bridge id)[UIColor colorWithRed:0.24 green:0.16 blue:0.20 alpha:1].CGColor,
                             (__bridge id)[UIColor colorWithRed:0.04 green:0.05 blue:0.08 alpha:1].CGColor];
        wallpaper.locations = @[@0, @0.5, @1];
        [_stage.layer addSublayer:wallpaper];
        _stage.layer.name = @"wallpaper";
        // The wallpaper is resized in layoutSubviews; keep a handle through the layer's sublayers.

        _under = [UIImageView new];
        _under.contentMode = UIViewContentModeScaleAspectFill;
        _under.clipsToBounds = YES;
        _under.layer.cornerRadius = 18;
        _under.alpha = 0.5;
        [_stage addSubview:_under];

        _card = [UIImageView new];
        _card.contentMode = UIViewContentModeScaleAspectFill;
        _card.clipsToBounds = YES;
        _card.layer.cornerRadius = 18;
        _card.layer.cornerCurve = kCACornerCurveContinuous;
        [_stage addSubview:_card];

        _fade = [CAGradientLayer layer];
        _fade.colors = @[(__bridge id)UIColor.clearColor.CGColor, (__bridge id)UIColor.blackColor.CGColor];
        [_stage.layer addSublayer:_fade];

        _time = [UILabel new];
        _time.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
        _time.textColor = [UIColor colorWithWhite:1 alpha:0.8];
        _time.textAlignment = NSTextAlignmentCenter;
        [_stage addSubview:_time];

        _ramp = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
        _ramp.userInteractionEnabled = NO;
        [_stage addSubview:_ramp];
    }
    return self;
}

- (void)dealloc {
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    CGFloat phoneWidth = MIN(width - 32, 260);
    CGFloat phoneHeight = MIN(height - 8, phoneWidth * 1.92);
    _phone.frame = CGRectMake((width - phoneWidth) / 2, (height - phoneHeight) / 2, phoneWidth, phoneHeight);
    _stage.frame = _phone.bounds;

    for (CALayer *layer in _stage.layer.sublayers) {
        if ([layer.name isEqual:@"wallpaper"]) layer.frame = _stage.bounds;
    }
    CGFloat pad = 18;
    CGFloat cardWidth = phoneWidth - pad * 2;
    _time.frame = CGRectMake(0, 26, phoneWidth, 20);
    _card.frame = CGRectMake(pad, phoneHeight * 0.38, cardWidth, phoneHeight * 0.30);
    _under.frame = CGRectInset(_card.frame, -8, 10);
    _fade.frame = CGRectMake(0, CGRectGetMinY(_card.frame) - 30, phoneWidth, CGRectGetHeight(_card.frame) + 60);
    _ramp.frame = CGRectMake(pad, CGRectGetMaxY(_card.frame) + 14, cardWidth, 84);
}

- (void)showSoon {
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(show) object:nil];
    [self performSelector:@selector(show) withObject:nil afterDelay:0.05];
}

- (void)show {
    SGLockStyle *style = SGLockStyleCurrent();
    if (!style) return;
    CGFloat width = _card.bounds.size.width, height = _card.bounds.size.height;
    if (width < 1 || height < 1) return;
    NSString *key = [NSString stringWithFormat:@"%@|%.0fx%.0f", style.styleId, width, height];
    if ([key isEqualToString:_cardShown]) return;
    UIImage *image = SGLockStyleThumbnail(style, CGSizeMake(width, height), nil);
    _card.image = image;
    _under.image = image;
    _cardShown = key;
    if (!_asked) {
        _asked = YES;
        SGLog(@"lock style preview: showing %@", style.styleId);
    }
}

@end
