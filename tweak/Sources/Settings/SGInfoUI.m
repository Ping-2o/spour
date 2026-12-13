#import "SGInfoUI.h"
#import "SGPageStyle.h"

static const CGFloat kRingSide = 44, kRingGap = 8, kCaptionHeight = 16, kPopoverPad = 20;

@implementation SGInfoChoice

- (instancetype)initWithCaption:(NSString *)caption {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = caption;

    _ring = [UIView new];
    _ring.userInteractionEnabled = NO;
    _ring.layer.borderWidth = 2;
    _ring.layer.cornerRadius = kRingSide / 2;
    [self addSubview:_ring];

    _caption = [UILabel new];
    _caption.text = caption;
    _caption.font = SGSubtitleFont();
    _caption.textColor = SGGrey();
    _caption.textAlignment = NSTextAlignmentCenter;
    _caption.adjustsFontSizeToFitWidth = YES;
    _caption.minimumScaleFactor = 0.7;
    _caption.userInteractionEnabled = NO;
    [self addSubview:_caption];
    [self showPicked];
    return self;
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(kRingSide, kRingSide + kRingGap + kCaptionHeight);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(kRingSide, self.bounds.size.width);
    _ring.frame = CGRectMake((self.bounds.size.width - side) / 2, 0, side, side);
    _ring.layer.cornerRadius = side / 2;
    _caption.frame = CGRectMake(0, CGRectGetMaxY(_ring.frame) + kRingGap, self.bounds.size.width, kCaptionHeight);
}

// The ring fills in the accent colour when picked and is a grey outline otherwise; the caption
// follows it, and VoiceOver hears which one is chosen.
- (void)setPicked:(BOOL)picked {
    if (_picked == picked) return;
    _picked = picked;
    [self showPicked];
}

- (void)showPicked {
    _ring.layer.borderColor = (_picked ? SGGreen() : SGGrey()).CGColor;
    _ring.backgroundColor = _picked ? [SGGreen() colorWithAlphaComponent:0.22] : UIColor.clearColor;
    _caption.textColor = _picked ? UIColor.whiteColor : SGGrey();
    self.accessibilityTraits = UIAccessibilityTraitButton | (_picked ? UIAccessibilityTraitSelected : 0);
}

// Pressed, the ring dips; the halved spring is Chroma's.
- (void)setHighlighted:(BOOL)highlighted {
    BOOL was = self.isHighlighted;
    [super setHighlighted:highlighted];
    if (highlighted == was) return;
    [UIView animateWithDuration:0.2 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_ring.transform = highlighted ? CGAffineTransformMakeScale(0.9, 0.9) : CGAffineTransformIdentity;
    } completion:nil];
}

@end

@implementation SGInfoChoicesView {
    NSArray<SGInfoChoice *> *_choices;
    void (^_pick)(NSInteger index);
    NSInteger _selectedIndex;
}

- (instancetype)initWithChoices:(NSArray<SGInfoChoice *> *)choices pick:(void (^)(NSInteger index))pick {
    if (!(self = [super initWithArrangedSubviews:choices])) return nil;
    self.axis = UILayoutConstraintAxisHorizontal;
    self.alignment = UIStackViewAlignmentCenter;
    self.distribution = UIStackViewDistributionFillEqually;
    self.spacing = 12;
    _choices = [choices copy];
    _pick = [pick copy];
    for (SGInfoChoice *choice in _choices) {
        [choice addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    }
    [self setSelectedIndex:0 animated:NO];
    return self;
}

- (NSInteger)selectedIndex { return _selectedIndex; }

- (void)setSelectedIndex:(NSInteger)index {
    [self setSelectedIndex:index animated:NO];
}

- (void)setSelectedIndex:(NSInteger)index animated:(BOOL)animated {
    _selectedIndex = index;
    void (^apply)(void) = ^{
        [self->_choices enumerateObjectsUsingBlock:^(SGInfoChoice *choice, NSUInteger i, BOOL *stop) {
            choice.picked = (NSInteger)i == index;
        }];
    };
    if (!animated) {
        apply();
        return;
    }
    [UIView animateWithDuration:0.25 animations:apply];
}

- (void)tapped:(SGInfoChoice *)sender {
    NSUInteger index = [_choices indexOfObject:sender];
    if (index == NSNotFound || (NSInteger)index == _selectedIndex) return;
    if (!_pick) {
        [self setSelectedIndex:(NSInteger)index animated:YES];
        return;
    }
    _pick((NSInteger)index);
}

@end

@implementation SGInfoPopover {
    UIView *_content;
}

- (instancetype)initWithContent:(UIView *)content {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _content = content;
    self.modalPresentationStyle = UIModalPresentationPopover;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    CGSize size = content.bounds.size;
    if (size.width <= 0) size = content.intrinsicContentSize;
    self.preferredContentSize = CGSizeMake(size.width + 2 * kPopoverPad, size.height + 2 * kPopoverPad);
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    [self.view addSubview:_content];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect area = CGRectInset(UIEdgeInsetsInsetRect(self.view.bounds, self.view.safeAreaInsets), kPopoverPad, kPopoverPad);
    CGSize size = _content.bounds.size;
    if (size.width <= 0) size = _content.intrinsicContentSize;
    _content.frame = CGRectMake(CGRectGetMidX(area) - size.width / 2, CGRectGetMidY(area) - size.height / 2, size.width, size.height);
}

@end

@implementation SGTextPopover {
    UIScrollView *_scroll;
    UILabel *_title;
    UILabel *_text;
}

- (instancetype)initWithTitle:(NSString *)title text:(NSString *)text {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _title = [UILabel new];
    _title.text = title;
    _title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _title.textColor = UIColor.whiteColor;
    _title.numberOfLines = 0;
    _title.accessibilityTraits = UIAccessibilityTraitHeader;

    _text = [UILabel new];
    _text.text = text;
    _text.font = [UIFont systemFontOfSize:15];
    _text.textColor = SGGrey();
    _text.numberOfLines = 0;

    CGFloat width = MIN(UIScreen.mainScreen.bounds.size.width - 40, 360);
    CGFloat titleHeight = [self heightOf:_title width:width];
    CGFloat textHeight = [self heightOf:_text width:width];
    CGFloat room = floor(UIScreen.mainScreen.bounds.size.height * 0.6);
    CGFloat wanted = titleHeight + 20 + (title.length ? 6 : 0) + textHeight + 20;
    self.preferredContentSize = CGSizeMake(width, MIN(wanted, room));
    self.modalPresentationStyle = UIModalPresentationPopover;
    return self;
}

// A label's height at a width, rounded up, or nothing when it has no text.
- (CGFloat)heightOf:(UILabel *)label width:(CGFloat)width {
    if (!label.text.length) return 0;
    return ceil([label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scroll.backgroundColor = UIColor.clearColor;
    _scroll.alwaysBounceVertical = NO;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    [_scroll addSubview:_title];
    [_scroll addSubview:_text];
    [self.view addSubview:_scroll];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width - 40;
    CGFloat y = 20;
    _title.frame = CGRectMake(20, y, width, [self heightOf:_title width:width]);
    y = CGRectGetMaxY(_title.frame) + (_title.text.length ? 6 : 0);
    _text.frame = CGRectMake(20, y, width, [self heightOf:_text width:width]);
    _scroll.contentSize = CGSizeMake(self.view.bounds.size.width, CGRectGetMaxY(_text.frame) + 20);
}

@end

@implementation SGPopoverDelegate

// Chroma answers None on every width: the ⓘ stays a popover instead of becoming a sheet.
- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller {
    return UIModalPresentationNone;
}

- (UIModalPresentationStyle)adaptivePresentationStyleForPresentationController:(UIPresentationController *)controller traitCollection:(UITraitCollection *)traitCollection {
    return UIModalPresentationNone;
}

- (void)presentationControllerDidDismiss:(UIPresentationController *)controller {
    if (_dismissed) _dismissed();
}

@end
