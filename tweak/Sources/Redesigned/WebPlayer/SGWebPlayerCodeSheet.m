// Web player: the full screen code (SGWebPlayerCodeSheet.h).
#import "SGWebPlayerCodeSheet.h"
#import "SGWebPlayerCodeView.h"
#import "Core/SGCore.h"
#import "Shared/WebPlayer/WebPlayer.h"

@implementation SGWebPlayerCodeSheet {
    SGWebPlayerCodeView *_code;
    UILabel *_title;
    UILabel *_link;
    UIButton *_close;
    UIButton *_copy;
    UIButton *_share;
    CGFloat _brightness;
    BOOL _brightened;
}

- (instancetype)initWithTitle:(NSString *)title {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    self.title = title;
    self.modalPresentationStyle = UIModalPresentationFullScreen;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;

    _title = [self label:@"Scan the code" size:22 weight:UIFontWeightSemibold color:UIColor.whiteColor];
    _title.textAlignment = NSTextAlignmentCenter;
    _link = [self label:@"" size:14 weight:UIFontWeightRegular color:[UIColor colorWithWhite:1 alpha:0.55]];
    _link.textAlignment = NSTextAlignmentCenter;
    _link.numberOfLines = 2;
    _link.lineBreakMode = NSLineBreakByCharWrapping;

    _code = [[SGWebPlayerCodeView alloc] initWithSide:220 radius:18];

    _close = [self button:@"Close" action:@selector(close:)];
    _copy = [self button:@"Copy link" action:@selector(copyLink:)];
    _share = [self button:@"Share link" action:@selector(shareLink:)];
    UIStackView *buttons = [[UIStackView alloc] initWithArrangedSubviews:@[_copy, _share]];
    buttons.axis = UILayoutConstraintAxisHorizontal;
    buttons.distribution = UIStackViewDistributionFillEqually;
    buttons.spacing = 12;

    for (UIView *view in @[_title, _code, _link, buttons, _close]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:view];
    }
    [NSLayoutConstraint activateConstraints:@[
        [_title.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:24],
        [_title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [_title.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [_code.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_code.centerYAnchor constraintEqualToAnchor:self.view.centerYAnchor constant:-40],
        [_code.widthAnchor constraintEqualToConstant:220],
        [_code.heightAnchor constraintEqualToConstant:220],
        [_link.topAnchor constraintEqualToAnchor:_code.bottomAnchor constant:20],
        [_link.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:32],
        [_link.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-32],
        [buttons.topAnchor constraintEqualToAnchor:_link.bottomAnchor constant:24],
        [buttons.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [buttons.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [buttons.heightAnchor constraintEqualToConstant:48],
        [_close.topAnchor constraintEqualToAnchor:buttons.bottomAnchor constant:12],
        [_close.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_close.heightAnchor constraintEqualToConstant:40],
    ]];
    [self refresh];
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
    button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    [button setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    button.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    button.layer.cornerRadius = 14;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)refresh {
    NSString *link = SGWebPlayerLink();
    _link.text = link;
    [_code showLink];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _code.layer.cornerRadius = 18;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self refresh];
    if (!_brightened) {
        _brightened = YES;
        _brightness = UIScreen.mainScreen.brightness;
        UIScreen.mainScreen.brightness = 1;
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self dim];
}

- (void)dealloc {
    [self dim];
}

- (void)dim {
    if (!_brightened) return;
    _brightened = NO;
    UIScreen.mainScreen.brightness = _brightness;
}

- (void)close:(id)sender {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)copyLink:(id)sender {
    UIPasteboard.generalPasteboard.string = SGWebPlayerLink();
    [_copy setTitle:@"Copied" forState:UIControlStateNormal];
}

- (void)shareLink:(id)sender {
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[SGWebPlayerLink()] applicationActivities:nil];
    share.popoverPresentationController.sourceView = _share;
    [self presentViewController:share animated:YES completion:nil];
}

@end
