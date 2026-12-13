#import "SGCardSheet.h"
#import "SGPageStyle.h"
#import "Core/SGGlass.h"

static const CGFloat kCardSide = 16, kCardPad = 20, kCardMax = 420, kGap = 12;

@implementation SGCardSheet {
    UIControl *_backdrop;
    UIView *_card;
    UILabel *_eyebrowLabel, *_headingLabel, *_bodyLabel, *_noteLabel;
    UIView *_heroView, *_accessoryHost, *_listHost;
    UIButton *_actionButton, *_secondaryButton, *_dismissButton;
    UIPanGestureRecognizer *_pan;
    BOOL _leaving, _keyboardUp, _layingOut;
    CGFloat _keyboardHeight;
}

- (instancetype)init {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    self.modalPresentationStyle = UIModalPresentationOverFullScreen;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    return self;
}

// One card at a time: it comes over whatever is on top, unless that is already a card or an alert.
- (void)present {
    UIViewController *top = SGTopController();
    if (!top || [top isKindOfClass:UIAlertController.class] || [top isKindOfClass:SGCardSheet.class]) return;
    _showing = YES;
    [top presentViewController:self animated:NO completion:nil];
}

- (CGFloat)cardRadius {
    if (@available(iOS 26.0, *)) return 38;
    return 28;
}

- (UILabel *)label:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;

    _backdrop = [UIControl new];
    _backdrop.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.45];
    [_backdrop addTarget:self action:@selector(backdropTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_backdrop];

    _card = [UIView new];
    _card.backgroundColor = SGCardBackground();
    _card.layer.cornerRadius = [self cardRadius];
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.clipsToBounds = YES;
    [self.view addSubview:_card];

    _eyebrowLabel = [self label:nil font:[UIFont systemFontOfSize:11 weight:UIFontWeightSemibold] color:SGGrey()];
    _headingLabel = [self label:nil font:[UIFont systemFontOfSize:22 weight:UIFontWeightBold] color:UIColor.whiteColor];
    _bodyLabel = [self label:nil font:[UIFont systemFontOfSize:14] color:SGGrey()];
    _noteLabel = [self label:nil font:[UIFont systemFontOfSize:11] color:SGGrey()];
    _listHost = [UIView new];
    _accessoryHost = [UIView new];
    for (UIView *view in @[_eyebrowLabel, _headingLabel, _bodyLabel, _noteLabel, _listHost, _accessoryHost]) [_card addSubview:view];

    _actionButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _actionButton.layer.cornerRadius = 22;
    _actionButton.clipsToBounds = YES;
    _actionButton.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [_actionButton setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [_actionButton addTarget:self action:@selector(act) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_actionButton];

    _secondaryButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _secondaryButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [_secondaryButton addTarget:self action:@selector(actSecondary) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_secondaryButton];

    _dismissButton = [UIButton buttonWithType:UIButtonTypeSystem];
    _dismissButton.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
    [_dismissButton setTitleColor:SGGrey() forState:UIControlStateNormal];
    [_dismissButton addTarget:self action:@selector(dismissCard) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_dismissButton];

    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    [_card addGestureRecognizer:_pan];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardMoved:) name:UIKeyboardWillChangeFrameNotification object:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _card.transform = CGAffineTransformMakeTranslation(0, 600);
    _backdrop.alpha = 0;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{
        self->_card.transform = CGAffineTransformIdentity;
        self->_backdrop.alpha = 1;
    } completion:^(BOOL done) {
        if (self.appeared) self.appeared();
    }];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    if (_layingOut) return;
    _layingOut = YES;

    _eyebrowLabel.text = self.eyebrow.uppercaseString;
    _headingLabel.text = self.heading;
    _bodyLabel.text = self.body;
    _noteLabel.text = self.note;
    [_actionButton setTitle:self.actionTitle forState:UIControlStateNormal];
    if (self.actionSymbol) [_actionButton setImage:[UIImage systemImageNamed:self.actionSymbol] forState:UIControlStateNormal];
    [_secondaryButton setTitle:self.secondaryTitle forState:UIControlStateNormal];
    [_dismissButton setTitle:self.dismissTitle ?: @"Not now" forState:UIControlStateNormal];
    _secondaryButton.hidden = self.secondaryTitle.length == 0;
    _dismissButton.hidden = self.dismissTitle.length == 0 && !self.secondaryTitle.length;

    CGRect bounds = self.view.bounds;
    CGFloat available = bounds.size.height - _keyboardHeight - self.view.safeAreaInsets.top - 24;
    CGFloat width = MIN(bounds.size.width - 2 * kCardSide, kCardMax);
    CGFloat content = width - 2 * kCardPad;
    CGFloat y = kCardPad;

    if (self.hero) {
        if (_heroView != self.hero) {
            [_heroView removeFromSuperview];
            _heroView = self.hero;
            [_card addSubview:_heroView];
        }
        _heroView.frame = CGRectMake(0, 0, width, 150);
        y = CGRectGetMaxY(_heroView.frame) + kCardPad;
    }

    CGFloat eyebrow = [self fit:_eyebrowLabel width:content];
    if (eyebrow) { _eyebrowLabel.frame = CGRectMake(kCardPad, y, content, eyebrow); y += eyebrow + 4; }
    CGFloat heading = [self fit:_headingLabel width:content];
    if (heading) { _headingLabel.frame = CGRectMake(kCardPad, y, content, heading); y += heading + 6; }
    CGFloat body = [self fit:_bodyLabel width:content];
    if (body) { _bodyLabel.frame = CGRectMake(kCardPad, y, content, body); y += body + kGap; }
    if (_listHost.subviews.count) {
        _listHost.frame = CGRectMake(kCardPad, y, content, MAX(_list.bounds.size.height, _list.intrinsicContentSize.height));
        y = CGRectGetMaxY(_listHost.frame) + kGap;
    }
    if (self.accessory) {
        if (_accessoryHost.subviews.firstObject != self.accessory) {
            [_accessoryHost.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
            [_accessoryHost addSubview:self.accessory];
        }
        CGSize size = [self.accessory sizeThatFits:CGSizeMake(content, CGFLOAT_MAX)];
        self.accessory.frame = CGRectMake(0, 0, content, size.height);
        _accessoryHost.frame = CGRectMake(kCardPad, y, content, size.height);
        y = CGRectGetMaxY(_accessoryHost.frame) + kGap;
    }
    CGFloat note = [self fit:_noteLabel width:content];
    if (note) { _noteLabel.frame = CGRectMake(kCardPad, y, content, note); y += note + kGap; }

    _actionButton.backgroundColor = self.color ?: SGGreen();
    _actionButton.frame = CGRectMake(kCardPad, y, content, 44);
    y += 44 + 8;
    if (!_secondaryButton.hidden) { _secondaryButton.frame = CGRectMake(kCardPad, y, content, 40); y += 40 + 4; }
    if (!_dismissButton.hidden) { _dismissButton.frame = CGRectMake(kCardPad, y, content, 36); y += 36; }
    y += 8;

    CGFloat height = MIN(y, available);
    BOOL fits = height < available - 40;
    CGFloat top = fits ? (bounds.size.height - height) / 2 : bounds.size.height - height - self.view.safeAreaInsets.bottom - 12;
    _card.frame = CGRectMake((bounds.size.width - width) / 2, MAX(12, top), width, height);
    _backdrop.frame = bounds;
    _layingOut = NO;
}

- (CGFloat)fit:(UILabel *)label width:(CGFloat)width {
    if (!label.text.length) { label.frame = CGRectZero; return 0; }
    CGFloat height = ceil([label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    return height;
}

- (UIView *)listView {
    if (!_list) self.list = [UIView new];
    if (_list.superview != _listHost) [_listHost addSubview:_list];
    return _list;
}

- (void)act {
    [self leaveThen:self.action];
}

- (void)actSecondary {
    [self leaveThen:self.secondary];
}

- (void)dismissCard {
    [self leaveThen:self.dismissed];
}

// Down and out, then the block runs once it is gone. Only the first ask counts.
- (void)leaveThen:(void (^)(void))then {
    if (_leaving) return;
    _leaving = YES;
    [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
        self->_card.transform = CGAffineTransformMakeTranslation(0, CGRectGetHeight(self->_card.bounds) + 40);
        self->_backdrop.alpha = 0;
    } completion:^(BOOL done) {
        self->_showing = NO;
        [self dismissViewControllerAnimated:NO completion:then];
    }];
}

- (void)keyboardMoved:(NSNotification *)note {
    CGRect end = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    _keyboardHeight = MAX(0, CGRectGetMaxY(self.view.bounds) - CGRectGetMinY(end));
    _keyboardUp = _keyboardHeight > 0;
    [self.view setNeedsLayout];
}

- (void)backdropTapped {
    [self dismissCard];
}

- (BOOL)accessibilityPerformEscape {
    [self dismissCard];
    return YES;
}

// Dragged down, the card follows the finger and the backdrop fades; past 30% of its height (or with
// speed) it goes, otherwise it springs back.
- (void)dragged:(UIPanGestureRecognizer *)pan {
    if (_leaving) return;
    CGFloat height = MAX(CGRectGetHeight(_card.bounds), 1);
    CGFloat y = MAX([pan translationInView:self.view].y, 0);
    UIGestureRecognizerState state = pan.state;
    if (state == UIGestureRecognizerStateBegan || state == UIGestureRecognizerStateChanged) {
        _card.transform = CGAffineTransformMakeTranslation(0, y);
        _backdrop.alpha = 1 - 0.6 * MIN(y / height, 1);
        return;
    }
    CGFloat speed = [pan velocityInView:self.view].y;
    if (state == UIGestureRecognizerStateEnded && (y > height * 0.3 || speed > 800)) {
        [self dismissCard];
        return;
    }
    [UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:0 animations:^{
        self->_card.transform = CGAffineTransformIdentity;
        self->_backdrop.alpha = 1;
    } completion:nil];
}

@end
