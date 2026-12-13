#import "SGRestartPill.h"
#import "SGPageStyle.h"
#import "Core/SGGlass.h"
#import "Core/SGPrefs.h"

static const CGFloat kSide = 20, kGlassRadius = 26, kButtonHeight = 36, kArmed = 2.5;

@implementation SGRestartButton

// A little wider than it looks, so the button is easy to hit in the pill.
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -2, -2), point);
}

- (void)sendAction:(SEL)action to:(id)target forEvent:(UIEvent *)event {
    if (CACurrentMediaTime() < _armedAt) return;
    [super sendAction:action to:target forEvent:event];
}

- (void)sendAction:(UIAction *)action {
    if (CACurrentMediaTime() < _armedAt) return;
    [super sendAction:action];
}

@end

@implementation SGRestartPill {
    UIVisualEffectView *_glass;
    SGRestartButton *_restart;
    UILabel *_detail;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.backgroundColor = UIColor.clearColor;

    _glass = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
    _glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _glass.clipsToBounds = YES;
    [self addSubview:_glass];

    _label = [UILabel new];
    _label.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _label.textColor = UIColor.whiteColor;
    _label.adjustsFontSizeToFitWidth = YES;
    _label.minimumScaleFactor = 0.8;

    _detail = [UILabel new];
    _detail.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    _detail.textColor = [UIColor colorWithWhite:1 alpha:0.8];
    _detail.adjustsFontSizeToFitWidth = YES;
    _detail.minimumScaleFactor = 0.8;

    _restart = [SGRestartButton buttonWithType:UIButtonTypeSystem];
    [_restart setTitle:@"Restart" forState:UIControlStateNormal];
    [_restart addTarget:self action:@selector(restartTapped) forControlEvents:UIControlEventTouchUpInside];
    [_glass.contentView addSubview:_label];
    [_glass.contentView addSubview:_detail];
    [_glass.contentView addSubview:_restart];

    self.accessibilityElements = @[_label, _restart];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = self.bounds.size.height, width = self.bounds.size.width;
    _glass.frame = self.bounds;
    SGShapeGlass(_glass, kGlassRadius, YES);

    [_restart sizeToFit];
    CGFloat buttonWidth = MAX(_restart.bounds.size.width + 28, 84);
    _restart.frame = CGRectMake(kSide, (height - kButtonHeight) / 2, buttonWidth, kButtonHeight);
    _restart.backgroundColor = SGGreen();
    _restart.tintColor = UIColor.whiteColor;
    _restart.layer.cornerRadius = kButtonHeight / 2;
    _restart.clipsToBounds = YES;

    CGFloat textX = CGRectGetMaxX(_restart.frame) + 12, textWidth = MAX(0, width - textX - kSide);
    BOOL hasDetail = _detail.text.length > 0;
    CGFloat labelHeight = 19, detailHeight = 15;
    CGFloat total = hasDetail ? labelHeight + detailHeight : labelHeight;
    _label.frame = CGRectMake(textX, (height - total) / 2, textWidth, labelHeight);
    _detail.frame = CGRectMake(textX, CGRectGetMaxY(_label.frame), textWidth, detailHeight);
}

- (void)arm {
    _restart.armedAt = CACurrentMediaTime() + kArmed;
}

- (void)showText:(NSString *)text detail:(NSString *)detail {
    BOOL changed = ![_label.text isEqualToString:text];
    _label.text = text;
    _detail.text = detail;
    _detail.hidden = detail.length == 0;
    self.accessibilityElements = detail.length ? @[_label, _restart, _detail] : @[_label, _restart];
    if (changed) [self arm];
    [self setNeedsLayout];
}

- (void)restartTapped {
    SGRestartSpotify();
}

@end

void SGRestartOffer(NSString *text, NSString *detail) {
    UIViewController *host = SGTopController();
    UIView *parent = host.view;
    if (!parent) return;
    [[parent viewWithTag:0x53475253] removeFromSuperview];
    CGFloat width = parent.bounds.size.width - 32, height = detail.length ? 64 : 52;
    SGRestartPill *pill = [[SGRestartPill alloc] initWithFrame:CGRectMake(16, parent.bounds.size.height - height - 24, width, height)];
    pill.tag = 0x53475253;
    pill.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    pill.alpha = 0;
    [pill showText:text detail:detail];
    [parent addSubview:pill];
    [UIView animateWithDuration:0.3 animations:^{ pill.alpha = 1; }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!pill.superview) return;
        [UIView animateWithDuration:0.3 animations:^{ pill.alpha = 0; } completion:^(BOOL done) { [pill removeFromSuperview]; }];
    });
}
