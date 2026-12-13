// Web player: the link card (SGWebPlayerLinkCard.h).
#import "SGWebPlayerLinkCard.h"
#import "SGWebPlayerCodeView.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/WebPlayer/WebPlayer.h"
#import "Settings/SGPageStyle.h"

@implementation SGWebPlayerLinkCard {
    SGWebPlayerCodeView *_code;
    UIView *_grow;
    UIView *_dot;
    UILabel *_status;
    UILabel *_link;
    UILabel *_scan;
    UIButton *_copy;
    UIButton *_share;
    BOOL _grown;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = SGRElevated(SGRNeutralField());
    self.layer.cornerRadius = SGRRadiusCard;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;

    _code = [[SGWebPlayerCodeView alloc] initWithSide:96 radius:12];

    _dot = [UIView new];
    _dot.layer.cornerRadius = 4;
    _dot.backgroundColor = SGRAccent();

    _status = [self label:@"" size:15 weight:UIFontWeightSemibold color:SGRPrimary()];
    _link = [self label:@"" size:12 weight:UIFontWeightRegular color:SGRSecondary()];
    _link.lineBreakMode = NSLineBreakByTruncatingMiddle;
    _scan = [self label:@"Scan to watch" size:12 weight:UIFontWeightMedium color:SGRTertiary()];

    _copy = [self button:@"Copy link" action:@selector(copyLink:)];
    _share = [self button:@"Share link" action:@selector(shareLink:)];
    _copy.alpha = _share.alpha = 0;
    _scan.alpha = 0;

    _grow = [UIView new];
    _grow.hidden = YES;
    for (UIView *view in @[_code, _dot, _status, _link, _scan, _copy, _share, _grow]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:view];
    }
    [NSLayoutConstraint activateConstraints:@[
        [_code.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:16],
        [_code.topAnchor constraintEqualToAnchor:self.topAnchor constant:16],
        [_code.widthAnchor constraintEqualToConstant:96],
        [_code.heightAnchor constraintEqualToConstant:96],
        [_dot.leadingAnchor constraintEqualToAnchor:_code.trailingAnchor constant:14],
        [_dot.topAnchor constraintEqualToAnchor:_code.topAnchor constant:6],
        [_dot.widthAnchor constraintEqualToConstant:8],
        [_dot.heightAnchor constraintEqualToConstant:8],
        [_status.leadingAnchor constraintEqualToAnchor:_dot.trailingAnchor constant:8],
        [_status.centerYAnchor constraintEqualToAnchor:_dot.centerYAnchor],
        [_status.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-16],
        [_link.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [_link.topAnchor constraintEqualToAnchor:_status.bottomAnchor constant:6],
        [_link.trailingAnchor constraintEqualToAnchor:_status.trailingAnchor],
        [_scan.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [_scan.topAnchor constraintEqualToAnchor:_link.bottomAnchor constant:8],
        [_copy.leadingAnchor constraintEqualToAnchor:_status.leadingAnchor],
        [_copy.topAnchor constraintEqualToAnchor:_scan.bottomAnchor constant:10],
        [_copy.heightAnchor constraintEqualToConstant:34],
        [_copy.widthAnchor constraintGreaterThanOrEqualToConstant:96],
        [_share.leadingAnchor constraintEqualToAnchor:_copy.trailingAnchor constant:8],
        [_share.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-16],
        [_share.centerYAnchor constraintEqualToAnchor:_copy.centerYAnchor],
        [_share.heightAnchor constraintEqualToAnchor:_copy.heightAnchor],
        [_share.widthAnchor constraintEqualToAnchor:_copy.widthAnchor],
        [self.bottomAnchor constraintGreaterThanOrEqualToAnchor:_code.bottomAnchor constant:16],
        [self.bottomAnchor constraintGreaterThanOrEqualToAnchor:_copy.bottomAnchor constant:16],
    ]];
    [self refresh];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (UILabel *)label:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    return label;
}

- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightMedium];
    [button setTitleColor:SGRPrimary() forState:UIControlStateNormal];
    button.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.10];
    button.layer.cornerRadius = 17;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)refresh {
    BOOL live = SGWebPlayerRunning();
    _status.text = live ? @"Web Player is on" : @"Web Player is off";
    _dot.backgroundColor = live ? SGRAccent() : SGRTertiary();
    _link.text = SGWebPlayerLink();
    [_code showLink];
}

- (void)grow {
    if (_grown) return;
    _grown = YES;
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0.4
        options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_scan.alpha = 1;
        self->_copy.alpha = 1;
        self->_share.alpha = 1;
    } completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _dot.layer.cornerRadius = _dot.bounds.size.height / 2;
}

- (void)copyLink:(id)sender {
    UIPasteboard.generalPasteboard.string = SGWebPlayerLink();
    [_copy setTitle:@"Copied" forState:UIControlStateNormal];
}

- (void)shareLink:(id)sender {
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[SGWebPlayerLink()] applicationActivities:nil];
    share.popoverPresentationController.sourceView = _share;
    [SGTopController() presentViewController:share animated:YES completion:nil];
}

@end
