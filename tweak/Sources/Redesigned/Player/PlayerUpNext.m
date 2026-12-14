#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/SGQueue.h"
#import "Shared/Player/SpeedPitch.h"
#import "Player.h"
#import "PlayerQueue.h"
#import "PlayerSpeedPanel.h"
#import "PlayerUpNext.h"

// The sizes the page is drawn at.
static const CGFloat kArt = 40, kArtRadius = 6;
static const CGFloat kRowHeight = 56;
static const CGFloat kHeaderHeight = 40;
static const CGFloat kActionWidth = 92;
static const CGFloat kCapsuleHeight = 44;
static const CGFloat kSleepStep = 15;

BOOL SGRUpNextEnabled(void) {
    return SGEnabled(SGRKeyUpNext);
}

#pragma mark - entries

typedef NS_ENUM(NSInteger, SGRUpNextKind) {
    SGRUpNextKindCurrent,
    SGRUpNextKindTrack,
    SGRUpNextKindSleep,
    SGRUpNextKindFooter,
};

@interface SGRUpNextEntry : NSObject
@property (nonatomic) SGRUpNextKind kind;
@property (nonatomic, strong) SGQueueItem *item;
@property (nonatomic, copy) NSString *line;
@property (nonatomic, copy) NSString *detail;
@property (nonatomic) BOOL last;
@end

@implementation SGRUpNextEntry
@end

@interface SGRUpNextSection : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) NSArray<SGRUpNextEntry *> *entries;
@end

@implementation SGRUpNextSection
@end

static NSString *timeText(double milliseconds) {
    if (milliseconds <= 0) return @"";
    NSInteger seconds = (NSInteger)llround(milliseconds / 1000);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
}

static NSString *sleepText(NSInteger minutes) {
    return minutes > 0 ? [NSString stringWithFormat:@"%ld min", (long)minutes] : @"Off";
}

#pragma mark - a row of the queue

@interface SGRUpNextRowCell : UICollectionViewCell
@property (nonatomic, readonly) UIImageView *artView;
@property (nonatomic, copy) void (^onPlayNext)(void);
- (void)showEntry:(SGRUpNextEntry *)entry selecting:(BOOL)selecting checked:(BOOL)checked;
- (void)setSelecting:(BOOL)selecting;
- (void)setChecked:(BOOL)checked animated:(BOOL)animated;
@end

@implementation SGRUpNextRowCell {
    UIView *_pane, *_playNextBody, *_body, *_check, *_ring;
    UIView *_flash;
    UIImageView *_tick, *_art, *_handle;
    UILabel *_title, *_artist, *_time;
    CALayer *_line;
    UIPanGestureRecognizer *_pan;
    BOOL _selecting, _checked, _history;
    CGFloat _shift, _swipe;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.clipsToBounds = YES;
    self.contentView.backgroundColor = UIColor.clearColor;

    _pane = [UIView new];
    _pane.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.22];
    [_pane addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(playNextTapped)]];
    [self.contentView addSubview:_pane];
    _playNextBody = [UIView new];
    _playNextBody.userInteractionEnabled = NO;
    [_pane addSubview:_playNextBody];
    UIImageView *playNext = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"text.line.first.and.arrowtriangle.forward"]];
    playNext.tintColor = SGRAccent();
    playNext.contentMode = UIViewContentModeScaleAspectFit;
    playNext.tag = 91;
    [_playNextBody addSubview:playNext];
    UILabel *playNextLabel = [UILabel new];
    playNextLabel.text = @"Play next";
    playNextLabel.font = SGRFont(UIFontTextStyleCaption2, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
    playNextLabel.textColor = SGRAccent();
    playNextLabel.textAlignment = NSTextAlignmentCenter;
    playNextLabel.tag = 92;
    [_playNextBody addSubview:playNextLabel];

    _body = [UIView new];
    _body.backgroundColor = SGRNeutralField();
    [self.contentView addSubview:_body];

    _flash = [UIView new];
    _flash.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.16];
    _flash.alpha = 0;
    _flash.userInteractionEnabled = NO;
    [_body addSubview:_flash];

    _ring = [UIView new];
    _ring.layer.borderWidth = 1.5;
    _ring.layer.cornerRadius = 10;
    _ring.userInteractionEnabled = NO;
    [_body addSubview:_ring];
    _check = [UIView new];
    _check.backgroundColor = SGRAccent();
    _check.layer.cornerRadius = 10;
    _check.hidden = YES;
    _check.userInteractionEnabled = NO;
    [_body addSubview:_check];
    _tick = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark"]];
    _tick.tintColor = UIColor.blackColor;
    _tick.contentMode = UIViewContentModeScaleAspectFit;
    [_check addSubview:_tick];

    _art = [UIImageView new];
    _art.contentMode = UIViewContentModeScaleAspectFill;
    _art.clipsToBounds = YES;
    _art.layer.cornerRadius = kArtRadius;
    _art.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.08];
    [_body addSubview:_art];

    _title = [UILabel new];
    _title.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
    _title.textColor = SGRPrimary();
    [_body addSubview:_title];
    _artist = [UILabel new];
    _artist.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
    _artist.textColor = SGRSecondary();
    [_body addSubview:_artist];
    _time = [UILabel new];
    _time.font = SGRMonospacedDigitsFont(SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge));
    _time.textColor = SGRTertiary();
    _time.textAlignment = NSTextAlignmentRight;
    [_body addSubview:_time];
    _handle = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"line.3.horizontal"]];
    _handle.tintColor = SGRTertiary();
    _handle.contentMode = UIViewContentModeScaleAspectFit;
    _handle.hidden = YES;
    [_body addSubview:_handle];

    _line = [CALayer layer];
    _line.backgroundColor = SGRHairline().CGColor;
    [_body.layer addSublayer:_line];

    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    _pan.delegate = (id)self;
    [self addGestureRecognizer:_pan];

    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (UIImageView *)artView {
    return _art;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    _onPlayNext = nil;
    _shift = _swipe = 0;
    _flash.alpha = 0;
    _pan.enabled = YES;
    [self setNeedsLayout];
}

- (void)showEntry:(SGRUpNextEntry *)entry selecting:(BOOL)selecting checked:(BOOL)checked {
    _history = NO;
    SGQueueItem *item = entry.item;
    if (entry.kind == SGRUpNextKindCurrent || entry.kind == SGRUpNextKindTrack) {
        _title.text = item.title;
        _artist.text = item.artist;
        _time.text = timeText(item.durationMs);
        _art.image = entry.kind == SGRUpNextKindCurrent ? SGRNowPlayingArtwork(NULL, NULL) : nil;
        if (!_art.image) _art.image = [UIImage systemImageNamed:@"music.note"];
        _art.contentMode = entry.kind == SGRUpNextKindCurrent ? UIViewContentModeScaleAspectFill : UIViewContentModeCenter;
        _title.textColor = entry.kind == SGRUpNextKindCurrent ? SGRAccent() : SGRPrimary();
        _pan.enabled = entry.kind == SGRUpNextKindTrack;
        self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", item.title, item.artist];
        self.accessibilityValue = entry.kind == SGRUpNextKindCurrent ? @"Playing" : timeText(item.durationMs);
    }
    _line.hidden = entry.last;
    [self setSelecting:selecting];
    [self setChecked:checked animated:NO];
    [self setNeedsLayout];
}

- (void)setSelecting:(BOOL)selecting {
    _selecting = selecting;
    _ring.hidden = !selecting;
    _check.hidden = !selecting || !_checked;
    if (selecting) {
        _shift = _swipe = 0;
        _pan.enabled = NO;
    }
    _ring.layer.borderColor = SGRTertiary().CGColor;
    [self setNeedsLayout];
}

- (void)setChecked:(BOOL)checked animated:(BOOL)animated {
    _checked = checked;
    _check.hidden = !_selecting || !checked;
    void (^mark)(void) = ^{
        self->_check.transform = checked ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.6, 0.6);
        self->_check.alpha = checked ? 1 : 0;
    };
    if (animated) {
        [UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:mark completion:nil];
    } else {
        mark();
    }
    self.accessibilityTraits = checked ? (UIAccessibilityTraitButton | UIAccessibilityTraitSelected) : UIAccessibilityTraitButton;
}

- (void)playNextTapped {
    if (_onPlayNext) _onPlayNext();
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    CGPoint translation = [pan translationInView:self];
    if (pan.state == UIGestureRecognizerStateChanged) {
        _swipe = MAX(-kActionWidth, MIN(0, translation.x + _shift));
        [self setNeedsLayout];
    } else if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        _shift = _swipe < -kActionWidth / 2 ? -kActionWidth : 0;
        [UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
            self->_swipe = self->_shift;
            [self layoutIfNeeded];
        } completion:nil];
    }
}

- (void)flash:(UIColor *)color {
    _flash.backgroundColor = color;
    _flash.alpha = 1;
    [UIView animateWithDuration:0.5 delay:0.1 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_flash.alpha = 0;
    } completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, height = self.contentView.bounds.size.height;
    _pane.frame = CGRectMake(width - kActionWidth, 0, kActionWidth, height);
    _playNextBody.frame = _pane.bounds;
    [_pane viewWithTag:91].frame = CGRectMake((kActionWidth - 22) / 2, height / 2 - 22, 22, 22);
    [_pane viewWithTag:92].frame = CGRectMake(0, height / 2 + 2, kActionWidth, 16);

    _body.frame = CGRectMake(_swipe, 0, width, height);
    _flash.frame = _body.bounds;
    CGFloat x = SGRSideMargin;
    if (_selecting) {
        _ring.frame = CGRectMake(x, (height - 20) / 2, 20, 20);
        _check.frame = _ring.frame;
        _tick.frame = CGRectInset(_check.bounds, 5, 5);
        x = CGRectGetMaxX(_ring.frame) + 12;
    }
    _art.frame = CGRectMake(x, (height - kArt) / 2, kArt, kArt);
    CGFloat textX = CGRectGetMaxX(_art.frame) + 12;
    CGFloat timeWidth = 48;
    CGFloat textWidth = MAX(0, width - textX - timeWidth - SGRSideMargin - (_selecting ? 0 : 8));
    _title.frame = CGRectMake(textX, 10, textWidth, 20);
    _artist.frame = CGRectMake(textX, 30, textWidth, 18);
    _time.frame = CGRectMake(width - timeWidth - SGRSideMargin, 0, timeWidth, height);
    _time.center = CGPointMake(_time.center.x, height / 2);
    _handle.frame = CGRectMake(width - SGRSideMargin - 18, (height - 14) / 2, 18, 14);
    _line.frame = CGRectMake(textX, height - 1 / UIScreen.mainScreen.scale, width - textX, 1 / UIScreen.mainScreen.scale);
}
@end

#pragma mark - headings, sleep and the end of the list

@interface SGRUpNextHeadingCell : UICollectionViewCell
@property (nonatomic, copy) void (^onButton)(void);
- (void)showTitle:(NSString *)title subtitle:(NSString *)subtitle button:(NSString *)button enabled:(BOOL)enabled;
@end

@implementation SGRUpNextHeadingCell {
    UILabel *_title, *_subtitle;
    UIButton *_button;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _title = [UILabel new];
    _title.font = SGRFont(UIFontTextStyleHeadline, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge);
    _title.textColor = SGRPrimary();
    [self.contentView addSubview:_title];
    _subtitle = [UILabel new];
    _subtitle.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
    _subtitle.textColor = SGRTertiary();
    [self.contentView addSubview:_subtitle];
    _button = [UIButton buttonWithType:UIButtonTypeSystem];
    _button.titleLabel.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
    [_button addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_button];
    return self;
}

- (void)showTitle:(NSString *)title subtitle:(NSString *)subtitle button:(NSString *)button enabled:(BOOL)enabled {
    _title.text = title;
    _subtitle.text = subtitle;
    [_button setTitle:button forState:UIControlStateNormal];
    _button.enabled = enabled;
    _button.hidden = button.length == 0;
    [self setNeedsLayout];
}

- (void)tapped {
    if (_onButton) _onButton();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, height = self.contentView.bounds.size.height;
    _title.frame = CGRectMake(SGRSideMargin, height - 26, width * 0.5, 22);
    CGFloat buttonWidth = _button.hidden ? 0 : 88;
    _subtitle.frame = CGRectMake(SGRSideMargin, height - 26, MAX(0, width - 2 * SGRSideMargin - buttonWidth), 22);
    _button.frame = CGRectMake(width - SGRSideMargin - buttonWidth, height - 26, buttonWidth, 22);
}
@end

@interface SGRUpNextSleepCell : UICollectionViewCell
@property (nonatomic, copy) void (^onAdjust)(NSInteger direction);
- (void)showLabel:(NSString *)label time:(NSString *)time accent:(UIColor *)accent;
@end

@implementation SGRUpNextSleepCell {
    UIView *_box, *_pill;
    UIImageView *_moon, *_chevrons;
    UILabel *_label, *_time;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _box = [UIView new];
    _box.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.06];
    _box.layer.cornerRadius = 12;
    [self.contentView addSubview:_box];
    _pill = [UIView new];
    _pill.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.1];
    _pill.layer.cornerRadius = 13;
    [_box addSubview:_pill];
    _moon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"moon.zzz"]];
    _moon.contentMode = UIViewContentModeScaleAspectFit;
    [_box addSubview:_moon];
    _label = [UILabel new];
    _label.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
    [_box addSubview:_label];
    _time = [UILabel new];
    _time.font = SGRMonospacedDigitsFont(SGRFont(UIFontTextStyleFootnote, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge));
    _time.textAlignment = NSTextAlignmentRight;
    [_box addSubview:_time];
    _chevrons = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.up.chevron.down"]];
    _chevrons.contentMode = UIViewContentModeScaleAspectFit;
    [_box addSubview:_chevrons];
    [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)]];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    return self;
}

- (void)showLabel:(NSString *)label time:(NSString *)time accent:(UIColor *)accent {
    _label.text = label;
    _time.text = time;
    _label.textColor = SGRPrimary();
    _time.textColor = accent;
    _moon.tintColor = accent;
    _chevrons.tintColor = SGRTertiary();
    self.accessibilityLabel = label;
    self.accessibilityValue = time;
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    if (pan.state != UIGestureRecognizerStateEnded) return;
    CGPoint move = [pan translationInView:self];
    if (fabs(move.y) < 20) return;
    if (_onAdjust) _onAdjust(move.y > 0 ? -1 : 1);
}

- (void)accessibilityIncrement {
    if (_onAdjust) _onAdjust(1);
}

- (void)accessibilityDecrement {
    if (_onAdjust) _onAdjust(-1);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, height = self.contentView.bounds.size.height;
    _box.frame = CGRectMake(SGRSideMargin, 4, width - 2 * SGRSideMargin, height - 8);
    _moon.frame = CGRectMake(14, (CGRectGetHeight(_box.bounds) - 20) / 2, 20, 20);
    _label.frame = CGRectMake(44, 0, width - 44 - 130, height);
    _chevrons.frame = CGRectMake(width - 2 * SGRSideMargin - 30, (height - 14) / 2, 12, 14);
    _time.frame = CGRectMake(width - 2 * SGRSideMargin - 120, 0, 84, height);
    _pill.frame = CGRectMake(width - 2 * SGRSideMargin - 130, (height - 26) / 2, 92, 26);
    _pill.hidden = _time.text.length == 0;
}
@end

@interface SGRUpNextFooterCell : UICollectionViewCell
- (void)showLine:(NSString *)line detail:(NSString *)detail accent:(UIColor *)accent;
@end

@implementation SGRUpNextFooterCell {
    UIView *_card;
    UIImageView *_icon;
    UILabel *_line, *_detail;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _card = [UIView new];
    _card.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.05];
    _card.layer.cornerRadius = 12;
    [self.contentView addSubview:_card];
    _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"infinity"]];
    _icon.contentMode = UIViewContentModeScaleAspectFit;
    [_card addSubview:_icon];
    _line = [UILabel new];
    _line.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
    [_card addSubview:_line];
    _detail = [UILabel new];
    _detail.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
    _detail.textColor = SGRSecondary();
    [_card addSubview:_detail];
    return self;
}

- (void)showLine:(NSString *)line detail:(NSString *)detail accent:(UIColor *)accent {
    _line.text = line;
    _line.textColor = SGRPrimary();
    _detail.text = detail;
    _icon.tintColor = accent;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, height = self.contentView.bounds.size.height;
    _card.frame = CGRectMake(SGRSideMargin, 4, width - 2 * SGRSideMargin, height - 8);
    _icon.frame = CGRectMake(14, (height - 22) / 2, 22, 22);
    _line.frame = CGRectMake(46, 8, width - 60 - 2 * SGRSideMargin, 20);
    _detail.frame = CGRectMake(46, 28, width - 60 - 2 * SGRSideMargin, 18);
}
@end

#pragma mark - the capsule bar and the select bar

typedef NS_ENUM(NSInteger, SGRUpNextCapsule) {
    SGRUpNextCapsuleShuffle,
    SGRUpNextCapsuleRepeat,
    SGRUpNextCapsuleAutoplay,
    SGRUpNextCapsuleSleep,
    SGRUpNextCapsuleSpeed,
    SGRUpNextCapsuleCount,
};

@interface SGRUpNextCapsuleButton : UIControl
@property (nonatomic, readonly) UIImageView *icon;
@property (nonatomic, readonly) UILabel *badge;
@property (nonatomic) BOOL on;
@property (nonatomic, strong) UIColor *accent;
@end

@implementation SGRUpNextCapsuleButton {
    UIView *_fill;
}

- (instancetype)initWithSymbol:(NSString *)symbol {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _fill = [UIView new];
    _fill.userInteractionEnabled = NO;
    _fill.layer.cornerRadius = 13;
    [self addSubview:_fill];
    _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    _icon.contentMode = UIViewContentModeScaleAspectFit;
    _icon.userInteractionEnabled = NO;
    [self addSubview:_icon];
    _badge = [UILabel new];
    _badge.font = SGRMonospacedDigitsFont(SGRFont(UIFontTextStyleCaption2, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge));
    _badge.textAlignment = NSTextAlignmentCenter;
    _badge.userInteractionEnabled = NO;
    [self addSubview:_badge];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self addTarget:self action:@selector(paint) forControlEvents:UIControlEventTouchUpInside];
    [self paint];
    return self;
}

- (void)setOn:(BOOL)on {
    _on = on;
    [self paint];
}

- (void)setAccent:(UIColor *)accent {
    _accent = accent;
    [self paint];
}

- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    self.alpha = enabled ? 1 : 0.35;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.transform = highlighted ? CGAffineTransformMakeScale(0.94, 0.94) : CGAffineTransformIdentity;
}

- (void)paint {
    UIColor *accent = _accent ?: SGRAccent();
    _fill.backgroundColor = _on ? [accent colorWithAlphaComponent:0.22] : [UIColor.whiteColor colorWithAlphaComponent:0.08];
    _icon.tintColor = _on ? accent : SGRSecondary();
    _badge.textColor = _on ? accent : SGRTertiary();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _fill.frame = self.bounds;
    _fill.layer.cornerRadius = CGRectGetHeight(self.bounds) / 2;
    CGFloat height = CGRectGetHeight(self.bounds), width = CGRectGetWidth(self.bounds);
    _icon.frame = CGRectMake((width - 20) / 2, (height - 20) / 2, 20, 20);
    _badge.frame = CGRectMake(0, height - 13, width, 11);
}
@end

@interface SGRUpNextCapsuleBar : UIView
@property (nonatomic, copy) void (^onTap)(SGRUpNextCapsule capsule);
- (void)showShuffle:(BOOL)shuffle repeat:(NSInteger)repeat autoplay:(BOOL)autoplay sleep:(NSString *)sleep speed:(NSString *)speed accent:(UIColor *)accent;
- (void)setEnabled:(BOOL)enabled forCapsule:(SGRUpNextCapsule)capsule;
@end

@implementation SGRUpNextCapsuleBar {
    UIStackView *_stack;
    SGRUpNextCapsuleButton *_buttons[SGRUpNextCapsuleCount];
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _stack = [UIStackView new];
    _stack.axis = UILayoutConstraintAxisHorizontal;
    _stack.distribution = UIStackViewDistributionFillEqually;
    _stack.spacing = SGRGrid;
    [self addSubview:_stack];
    NSArray<NSString *> *symbols = @[@"shuffle", @"repeat", @"infinity", @"moon.zzz", @"speedometer"];
    for (NSInteger i = 0; i < SGRUpNextCapsuleCount; i++) {
        SGRUpNextCapsuleButton *button = [[SGRUpNextCapsuleButton alloc] initWithSymbol:symbols[i]];
        button.tag = i;
        [button addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [_stack addArrangedSubview:button];
        _buttons[i] = button;
    }
    return self;
}

- (void)tapped:(SGRUpNextCapsuleButton *)button {
    if (self.onTap) self.onTap((SGRUpNextCapsule)button.tag);
}

- (void)showShuffle:(BOOL)shuffle repeat:(NSInteger)repeat autoplay:(BOOL)autoplay sleep:(NSString *)sleep speed:(NSString *)speed accent:(UIColor *)accent {
    (void)speed;
    for (NSInteger i = 0; i < SGRUpNextCapsuleCount; i++) _buttons[i].accent = accent;
    _buttons[SGRUpNextCapsuleShuffle].on = shuffle;
    _buttons[SGRUpNextCapsuleShuffle].accessibilityLabel = @"Shuffle";
    _buttons[SGRUpNextCapsuleRepeat].on = repeat > 0;
    _buttons[SGRUpNextCapsuleRepeat].badge.text = repeat == 2 ? @"1" : @"";
    _buttons[SGRUpNextCapsuleRepeat].accessibilityLabel = repeat == 2 ? @"Repeat one" : repeat == 1 ? @"Repeat" : @"Repeat off";
    _buttons[SGRUpNextCapsuleAutoplay].on = autoplay;
    _buttons[SGRUpNextCapsuleAutoplay].accessibilityLabel = @"Autoplay";
    _buttons[SGRUpNextCapsuleSleep].on = sleep.length > 0 && ![sleep isEqualToString:@"Off"];
    _buttons[SGRUpNextCapsuleSleep].badge.text = _buttons[SGRUpNextCapsuleSleep].on ? sleep : @"";
    _buttons[SGRUpNextCapsuleSleep].accessibilityLabel = [NSString stringWithFormat:@"Sleep timer, %@", sleep.length ? sleep : @"off"];
    _buttons[SGRUpNextCapsuleSpeed].on = fabs(SGPlayerSpeed() - 1) > 0.001;
    _buttons[SGRUpNextCapsuleSpeed].badge.text = [NSString stringWithFormat:@"%.2gx", SGPlayerSpeed()];
    _buttons[SGRUpNextCapsuleSpeed].accessibilityLabel = [NSString stringWithFormat:@"Speed, %.2g", SGPlayerSpeed()];
}

- (void)setEnabled:(BOOL)enabled forCapsule:(SGRUpNextCapsule)capsule {
    if (capsule < 0 || capsule >= SGRUpNextCapsuleCount) return;
    _buttons[capsule].enabled = enabled;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _stack.frame = self.bounds;
}
@end

@interface SGRUpNextSelectBar : UIView
@property (nonatomic, copy) void (^onPlayNext)(void);
@property (nonatomic, copy) void (^onMoveToEnd)(void);
@property (nonatomic, copy) void (^onRemove)(void);
- (void)showCount:(NSUInteger)count playNext:(BOOL)playNext moveToEnd:(BOOL)moveToEnd remove:(BOOL)remove;
@end

@implementation SGRUpNextSelectBar {
    UILabel *_count;
    UIButton *_playNext, *_moveToEnd, *_remove;
    UIStackView *_stack;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _count = [UILabel new];
    _count.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
    _count.textColor = SGRPrimary();
    [self addSubview:_count];
    _stack = [UIStackView new];
    _stack.axis = UILayoutConstraintAxisHorizontal;
    _stack.distribution = UIStackViewDistributionFillEqually;
    _stack.spacing = SGRGrid;
    [self addSubview:_stack];
    NSArray *titles = @[@"Play next", @"Move to end", @"Remove"];
    NSArray *selectors = @[NSStringFromSelector(@selector(playNextTapped)), NSStringFromSelector(@selector(moveToEndTapped)), NSStringFromSelector(@selector(removeTapped))];
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setTitle:titles[i] forState:UIControlStateNormal];
        button.titleLabel.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
        button.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.1];
        button.layer.cornerRadius = 14;
        [button addTarget:self action:NSSelectorFromString(selectors[i]) forControlEvents:UIControlEventTouchUpInside];
        [_stack addArrangedSubview:button];
        [buttons addObject:button];
    }
    _playNext = buttons[0];
    _moveToEnd = buttons[1];
    _remove = buttons[2];
    return self;
}

- (void)showCount:(NSUInteger)count playNext:(BOOL)playNext moveToEnd:(BOOL)moveToEnd remove:(BOOL)remove {
    _count.text = count == 1 ? @"1 selected" : [NSString stringWithFormat:@"%lu selected", (unsigned long)count];
    _playNext.enabled = playNext;
    _moveToEnd.enabled = moveToEnd;
    _remove.enabled = remove;
    for (UIButton *button in @[_playNext, _moveToEnd, _remove]) button.alpha = button.enabled ? 1 : 0.35;
}

- (void)playNextTapped { if (self.onPlayNext) self.onPlayNext(); }
- (void)moveToEndTapped { if (self.onMoveToEnd) self.onMoveToEnd(); }
- (void)removeTapped { if (self.onRemove) self.onRemove(); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    _count.frame = CGRectMake(SGRSideMargin, 0, width - 2 * SGRSideMargin, 20);
    _stack.frame = CGRectMake(SGRSideMargin, 24, width - 2 * SGRSideMargin, 32);
}
@end

#pragma mark - the toast

@interface SGRUpNextToast : UIView
- (void)show:(NSString *)text action:(NSString *)action handler:(void (^)(void))handler;
- (void)dismiss;
@end

@implementation SGRUpNextToast {
    UIView *_glass;
    UILabel *_text;
    UIButton *_action;
    void (^_handler)(void);
    NSTimer *_timer;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.alpha = 0;
    self.userInteractionEnabled = YES;
    _glass = [UIView new];
    _glass.backgroundColor = [UIColor colorWithWhite:0.16 alpha:0.96];
    _glass.layer.cornerRadius = 20;
    _glass.layer.borderWidth = 1;
    _glass.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.12].CGColor;
    [self addSubview:_glass];
    _text = [UILabel new];
    _text.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge);
    _text.textColor = SGRPrimary();
    [_glass addSubview:_text];
    _action = [UIButton buttonWithType:UIButtonTypeSystem];
    _action.titleLabel.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge);
    [_action addTarget:self action:@selector(acted) forControlEvents:UIControlEventTouchUpInside];
    [_glass addSubview:_action];
    UITapGestureRecognizer *swipeDown = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)];
    [_glass addGestureRecognizer:swipeDown];
    return self;
}

- (void)show:(NSString *)text action:(NSString *)action handler:(void (^)(void))handler {
    _text.text = text;
    _handler = [handler copy];
    [_action setTitle:action forState:UIControlStateNormal];
    _action.hidden = action.length == 0;
    [_timer invalidate];
    _timer = [NSTimer scheduledTimerWithTimeInterval:action.length ? 5 : 2.5 target:self selector:@selector(dismiss) userInfo:nil repeats:NO];
    [self setNeedsLayout];
    [UIView animateWithDuration:0.3 animations:^{ self.alpha = 1; }];
}

- (void)acted {
    void (^handler)(void) = _handler;
    [self dismiss];
    if (handler) handler();
}

- (void)dismiss {
    [_timer invalidate];
    _timer = nil;
    [UIView animateWithDuration:0.3 animations:^{ self.alpha = 0; }];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = MIN(CGRectGetWidth(self.bounds) - 2 * SGRSideMargin, 420);
    CGFloat actionWidth = _action.hidden ? 0 : 96;
    CGSize text = [_text sizeThatFits:CGSizeMake(width - 32 - actionWidth, 40)];
    CGFloat height = 44;
    _glass.frame = CGRectMake((CGRectGetWidth(self.bounds) - width) / 2, 0, width, height);
    _text.frame = CGRectMake(16, (height - text.height) / 2, width - 32 - actionWidth, text.height);
    _action.frame = CGRectMake(width - actionWidth - 12, 0, actionWidth, height);
}
@end

#pragma mark - the list, its layout and its host

// The fade at the list's two ends: the rows dissolve under the capsule bar and above the toast.
@interface SGRUpNextEdgeMask : UIView
@end

@implementation SGRUpNextEdgeMask
+ (Class)layerClass {
    return CAGradientLayer.class;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor,
                        (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    gradient.locations = @[@0, @0.06, @0.94, @1];
    gradient.startPoint = CGPointMake(0.5, 0);
    gradient.endPoint = CGPointMake(0.5, 1);
}
@end

// The cut under the capsule bar: a solid layer with a gradient over it, so rows pass under the bar
// rather than appearing at its edge. `clear` and `solid` are where the gradient starts and ends, as
// fractions of the cut's height.
@interface SGRUpNextCut : CALayer
@end

@implementation SGRUpNextCut {
    CAGradientLayer *_fade;
    CALayer *_below;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _below = [CALayer layer];
    [self addSublayer:_below];
    _fade = [CAGradientLayer layer];
    _fade.startPoint = CGPointMake(0.5, 0);
    _fade.endPoint = CGPointMake(0.5, 1);
    [self addSublayer:_fade];
    return self;
}

- (void)placeIn:(CGRect)frame clear:(double)clear solid:(double)solid {
    self.frame = frame;
    _below.frame = self.bounds;
    _below.backgroundColor = UIColor.blackColor.CGColor;
    _fade.frame = self.bounds;
    _fade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor];
    _fade.locations = @[@(MAX(0, MIN(1, clear))), @(MAX(0, MIN(1, solid)))];
}
@end

// Why a layout pass was invalidated: when only the pinned bar moved, the rows need no new attributes.
@interface SGRUpNextLayoutContext : UICollectionViewLayoutInvalidationContext
@property (nonatomic) BOOL pinsOnly;
@end

@implementation SGRUpNextLayoutContext
@end

@interface SGRUpNextLayout : UICollectionViewFlowLayout
@end

@implementation SGRUpNextLayout
- (instancetype)init {
    self = [super init];
    if (self) {
        self.minimumLineSpacing = 0;
        self.minimumInteritemSpacing = 0;
        self.headerReferenceSize = CGSizeMake(1, kHeaderHeight);
    }
    return self;
}

+ (Class)invalidationContextClass {
    return SGRUpNextLayoutContext.class;
}

- (BOOL)shouldInvalidateLayoutForBoundsChange:(CGRect)newBounds {
    return YES;
}

- (UICollectionViewLayoutInvalidationContext *)invalidationContextForBoundsChange:(CGRect)newBounds {
    SGRUpNextLayoutContext *context = (SGRUpNextLayoutContext *)[super invalidationContextForBoundsChange:newBounds];
    context.pinsOnly = CGSizeEqualToSize(newBounds.size, self.collectionView.bounds.size);
    return context;
}
@end

@interface SGRUpNextList : UICollectionView
@property (nonatomic, copy) void (^onLayout)(void);
@end

@implementation SGRUpNextList
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.onLayout) self.onLayout();
}
@end

@class SGRUpNextContent;

@interface SGRUpNextHost : UIView
@property (nonatomic, weak) SGRUpNextContent *owner;
@end

// Watches the player for the speed capsule: speed is not part of SPTPlayerState, so each report is
// also when SGPlayerSpeed() is read again (Shared/Player/SpeedPitch.h).
@interface SGRUpNextSpeedWatcher : NSObject <SGPlayerStateObserver>
@property (nonatomic, copy) void (^onChange)(void);
@end

@implementation SGRUpNextSpeedWatcher
- (instancetype)init {
    self = [super init];
    if (self) SGAddPlayerStateObserver(self);
    return self;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (self.onChange) self.onChange();
}
@end

#pragma mark - the content

@interface SGRUpNextContent : NSObject <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@property (nonatomic, readonly) SGRUpNextHost *view;
@property (nonatomic, readonly) BOOL selecting;
@property (nonatomic, readonly) NSUInteger selectedCount;
- (void)reload;
- (void)endSelecting;
- (void)layoutInHost:(SGRUpNextHost *)host;
@end

@implementation SGRUpNextContent {
    SGRUpNextHost *_view;
    SGRUpNextList *_list;
    SGRUpNextLayout *_layout;
    SGRUpNextCapsuleBar *_bar;
    SGRUpNextSelectBar *_selectBar;
    SGRUpNextToast *_toast;
    SGRUpNextEdgeMask *_edgeMask;
    SGRUpNextCut *_cut;
    SGQueueSnapshot *_snapshot;
    NSArray<SGRUpNextSection *> *_sections;
    NSMutableOrderedSet<NSString *> *_checked;
    SGRUpNextSpeedWatcher *_watcher;
    BOOL _selecting;
    NSInteger _sleepMinutes;
    NSTimer *_sleepTimer;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _checked = [NSMutableOrderedSet orderedSet];

    _view = [[SGRUpNextHost alloc] initWithFrame:CGRectZero];
    _view.owner = self;
    _view.backgroundColor = UIColor.clearColor;

    _layout = [SGRUpNextLayout new];
    _list = [[SGRUpNextList alloc] initWithFrame:CGRectZero collectionViewLayout:_layout];
    _list.backgroundColor = UIColor.clearColor;
    _list.alwaysBounceVertical = YES;
    _list.showsVerticalScrollIndicator = YES;
    _list.dataSource = self;
    _list.delegate = self;
    _list.contentInset = UIEdgeInsetsMake(0, 0, 24, 0);
    [_list registerClass:SGRUpNextRowCell.class forCellWithReuseIdentifier:@"row"];
    [_list registerClass:SGRUpNextSleepCell.class forCellWithReuseIdentifier:@"sleep"];
    [_list registerClass:SGRUpNextFooterCell.class forCellWithReuseIdentifier:@"footer"];
    [_list registerClass:SGRUpNextHeadingCell.class forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"heading"];
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)];
    hold.minimumPressDuration = 0.45;
    [_list addGestureRecognizer:hold];
    [_view addSubview:_list];
    _edgeMask = [SGRUpNextEdgeMask new];
    _list.maskView = _edgeMask;
    _cut = [SGRUpNextCut new];
    [_view.layer insertSublayer:_cut above:_list.layer];

    _bar = [[SGRUpNextCapsuleBar alloc] initWithFrame:CGRectZero];
    __weak SGRUpNextContent *weakSelf = self;
    _bar.onTap = ^(SGRUpNextCapsule capsule) { [weakSelf capsuleTapped:capsule]; };
    [_view addSubview:_bar];

    _selectBar = [[SGRUpNextSelectBar alloc] initWithFrame:CGRectZero];
    _selectBar.hidden = YES;
    _selectBar.onPlayNext = ^{ [weakSelf playSelected]; };
    _selectBar.onMoveToEnd = ^{ [weakSelf toast:@"Moving rows in the queue is not something the player lets the mod do"]; };
    _selectBar.onRemove = ^{ [weakSelf toast:@"Removing from the queue is not something the player lets the mod do"]; };
    [_view addSubview:_selectBar];

    _toast = [[SGRUpNextToast alloc] initWithFrame:CGRectZero];
    [_view addSubview:_toast];

    __weak SGRUpNextContent *weakContent = self;
    _watcher = [SGRUpNextSpeedWatcher new];
    _watcher.onChange = ^{ [weakContent reload]; };
    [self reload];
    return self;
}

- (SGRUpNextHost *)view {
    return _view;
}

- (BOOL)selecting {
    return _selecting;
}

- (NSUInteger)selectedCount {
    return _checked.count;
}

#pragma mark building the sections

- (SGRUpNextEntry *)entryForItem:(SGQueueItem *)item kind:(SGRUpNextKind)kind last:(BOOL)last {
    SGRUpNextEntry *entry = [SGRUpNextEntry new];
    entry.kind = kind;
    entry.item = item;
    entry.last = last;
    return entry;
}

- (void)reload {
    SGQueueSnapshot *snapshot = [SGQueueSnapshot snapshotWithState:SGPlayerState()];
    if ([snapshot isEqualToList:_snapshot] && _sections) {
        [_bar showShuffle:snapshot.shuffle repeat:snapshot.repeatMode autoplay:NO sleep:sleepText(_sleepMinutes) speed:nil accent:SGRAccent()];
        return;
    }
    _snapshot = snapshot;
    NSMutableArray<SGRUpNextSection *> *sections = [NSMutableArray array];

    if (snapshot.current) {
        SGRUpNextSection *section = [SGRUpNextSection new];
        section.entries = @[[self entryForItem:snapshot.current kind:SGRUpNextKindCurrent last:YES]];
        [sections addObject:section];
    }

    NSMutableArray<SGRUpNextEntry *> *next = [NSMutableArray array];
    for (NSUInteger i = 0; i < snapshot.next.count; i++) {
        [next addObject:[self entryForItem:snapshot.next[i] kind:SGRUpNextKindTrack last:NO]];
    }
    SGRUpNextEntry *sleep = [SGRUpNextEntry new];
    sleep.kind = SGRUpNextKindSleep;
    sleep.line = @"Sleep timer";
    sleep.detail = sleepText(_sleepMinutes);
    sleep.last = YES;
    [next addObject:sleep];
    SGRUpNextSection *nextSection = [SGRUpNextSection new];
    nextSection.title = next.count > 1 ? @"Next in queue" : @"Next in queue";
    nextSection.entries = next;
    [sections addObject:nextSection];

    if (snapshot.history.count) {
        NSMutableArray<SGRUpNextEntry *> *history = [NSMutableArray array];
        NSUInteger limit = MIN(snapshot.history.count, 100);
        for (NSUInteger i = 0; i < limit; i++) {
            [history addObject:[self entryForItem:snapshot.history[i] kind:SGRUpNextKindTrack last:NO]];
        }
        SGRUpNextEntry *footer = [SGRUpNextEntry new];
        footer.kind = SGRUpNextKindFooter;
        footer.line = @"End of history";
        footer.detail = @"What played before this track";
        footer.last = YES;
        [history addObject:footer];
        SGRUpNextSection *historySection = [SGRUpNextSection new];
        historySection.title = @"History";
        historySection.entries = history;
        [sections addObject:historySection];
    }

    _sections = sections;
    [_list reloadData];
    [_bar showShuffle:snapshot.shuffle repeat:snapshot.repeatMode autoplay:NO sleep:sleepText(_sleepMinutes) speed:nil accent:SGRAccent()];
    [_bar setEnabled:YES forCapsule:SGRUpNextCapsuleAutoplay];
    if (_selecting) [self updateSelectBar];
}

- (void)layoutInHost:(SGRUpNextHost *)host {
    CGRect bounds = host.bounds;
    CGFloat barHeight = kCapsuleHeight + 2 * SGRGrid;
    _bar.frame = CGRectMake(0, 0, bounds.size.width, barHeight);
    _selectBar.frame = _bar.frame;
    CGFloat listTop = barHeight;
    _list.frame = CGRectMake(0, listTop, bounds.size.width, MAX(0, bounds.size.height - listTop));
    _edgeMask.frame = _list.bounds;
    [_edgeMask setNeedsLayout];
    [_cut placeIn:CGRectMake(0, 0, bounds.size.width, barHeight + SGRGrid) clear:0.45 solid:0.95];
    _layout.itemSize = CGSizeMake(bounds.size.width, kRowHeight);
    _layout.sectionInset = UIEdgeInsetsMake(0, 0, SGRGrid, 0);
    _toast.frame = CGRectMake(0, CGRectGetMaxY(_list.frame) - 56, bounds.size.width, 44);
}

#pragma mark collection view

- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)collectionView {
    return _sections.count;
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return _sections[section].entries.count;
}

- (SGRUpNextEntry *)entryAt:(NSIndexPath *)indexPath {
    return _sections[indexPath.section].entries[indexPath.item];
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    SGRUpNextEntry *entry = [self entryAt:indexPath];
    if (entry.kind == SGRUpNextKindSleep) {
        SGRUpNextSleepCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"sleep" forIndexPath:indexPath];
        [cell showLabel:entry.line time:entry.detail accent:SGRAccent()];
        cell.onAdjust = ^(NSInteger direction) {
            [self adjustSleep:direction];
        };
        return cell;
    }
    if (entry.kind == SGRUpNextKindFooter) {
        SGRUpNextFooterCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"footer" forIndexPath:indexPath];
        [cell showLine:entry.line detail:entry.detail accent:SGRAccent()];
        return cell;
    }
    SGRUpNextRowCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"row" forIndexPath:indexPath];
    NSString *uri = entry.item.uri;
    [cell showEntry:entry selecting:_selecting checked:uri && [_checked containsObject:uri]];
    cell.onPlayNext = ^{
        [self playEntry:entry];
    };
    return cell;
}

- (UICollectionReusableView *)collectionView:(UICollectionView *)collectionView viewForSupplementaryElementOfKind:(NSString *)kind atIndexPath:(NSIndexPath *)indexPath {
    SGRUpNextHeadingCell *heading = [collectionView dequeueReusableSupplementaryViewOfKind:kind withReuseIdentifier:@"heading" forIndexPath:indexPath];
    SGRUpNextSection *section = _sections[indexPath.section];
    [heading showTitle:section.title subtitle:nil button:nil enabled:NO];
    return heading;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout referenceSizeForHeaderInSection:(NSInteger)section {
    return _sections[section].title.length ? CGSizeMake(collectionView.bounds.size.width, kHeaderHeight) : CGSizeZero;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    [collectionView deselectItemAtIndexPath:indexPath animated:NO];
    SGRUpNextEntry *entry = [self entryAt:indexPath];
    if (entry.kind == SGRUpNextKindSleep) {
        [self adjustSleep:1];
        return;
    }
    if (entry.kind != SGRUpNextKindTrack) return;
    if (_selecting) {
        if (entry.item.uri && [_checked containsObject:entry.item.uri]) [_checked removeObject:entry.item.uri];
        else if (entry.item.uri) [_checked addObject:entry.item.uri];
        [collectionView reloadItemsAtIndexPaths:@[indexPath]];
        [self updateSelectBar];
        return;
    }
    [self playEntry:entry];
}

- (void)held:(UILongPressGestureRecognizer *)hold {
    if (hold.state != UIGestureRecognizerStateBegan) return;
    CGPoint point = [hold locationInView:_list];
    NSIndexPath *indexPath = [_list indexPathForItemAtPoint:point];
    if (!indexPath) return;
    SGRUpNextEntry *entry = [self entryAt:indexPath];
    if (entry.kind != SGRUpNextKindTrack) return;
    _selecting = YES;
    if (entry.item.uri) [_checked addObject:entry.item.uri];
    _bar.hidden = YES;
    _selectBar.hidden = NO;
    [_list reloadData];
    [self updateSelectBar];
    UIImpactFeedbackGenerator *haptics = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    [haptics impactOccurred];
}

- (void)updateSelectBar {
    NSUInteger count = _checked.count;
    [_selectBar showCount:count playNext:count > 0 moveToEnd:NO remove:NO];
}

- (void)endSelecting {
    _selecting = NO;
    [_checked removeAllObjects];
    _selectBar.hidden = YES;
    _bar.hidden = NO;
    [_list reloadData];
}

#pragma mark doing things

- (void)playEntry:(SGRUpNextEntry *)entry {
    id<SPTPlayer> player = SGPlayer();
    if (!entry.item.track || !player) {
        [self toast:@"The player is not ready"];
        return;
    }
    [player skipToNextTrackWithOptions:nil track:entry.item.track];
}

- (void)playSelected {
    id<SPTPlayer> player = SGPlayer();
    for (SGQueueItem *item in _snapshot.next) {
        if (![_checked containsObject:item.uri]) continue;
        if (player) [player skipToNextTrackWithOptions:nil track:item.track];
        return;
    }
    [self toast:@"Those rows are not ahead of the track playing"];
}

- (void)capsuleTapped:(SGRUpNextCapsule)capsule {
    id<SPTPlayer> player = SGPlayer();
    switch (capsule) {
        case SGRUpNextCapsuleShuffle:
            if (player) [player setShufflingContext:!_snapshot.shuffle];
            break;
        case SGRUpNextCapsuleRepeat: {
            NSInteger next = (_snapshot.repeatMode + 1) % 3;
            if (player) {
                [player setRepeatingContext:next == 1];
                [player setRepeatingTrack:next == 2];
            }
            break;
        }
        case SGRUpNextCapsuleAutoplay:
            [self toast:@"Autoplay is Spotify's own setting"];
            break;
        case SGRUpNextCapsuleSleep:
            [self adjustSleep:1];
            break;
        case SGRUpNextCapsuleSpeed:
            [SGRSpeedPitchPanel presentFromBar:_bar];
            break;
        default:
            break;
    }
}

- (void)adjustSleep:(NSInteger)direction {
    _sleepMinutes = MAX(0, MIN(120, _sleepMinutes + direction * kSleepStep));
    [_sleepTimer invalidate];
    _sleepTimer = nil;
    if (_sleepMinutes > 0) {
        __weak SGRUpNextContent *weakSelf = self;
        _sleepTimer = [NSTimer scheduledTimerWithTimeInterval:_sleepMinutes * 60 repeats:NO block:^(NSTimer *timer) {
            SGRUpNextContent *strongSelf = weakSelf;
            if (!strongSelf) return;
            [SGPlayer() pause:nil];
            strongSelf->_sleepMinutes = 0;
            [strongSelf toast:@"Sleep timer ended, Spotify paused"];
            [strongSelf reload];
        }];
    }
    [_list reloadData];
    [_bar showShuffle:_snapshot.shuffle repeat:_snapshot.repeatMode autoplay:NO sleep:sleepText(_sleepMinutes) speed:nil accent:SGRAccent()];
    [self toast:_sleepMinutes > 0 ? [NSString stringWithFormat:@"Spotify will pause in %ld minutes", (long)_sleepMinutes] : @"Sleep timer off"];
}

- (void)toast:(NSString *)text {
    [_toast show:text action:nil handler:nil];
}
@end

@implementation SGRUpNextHost
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self.owner reload];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self.owner layoutInHost:self];
}
@end

#pragma mark - the page

@interface SGRUpNextPanel : UIViewController
@end

@implementation SGRUpNextPanel {
    UILabel *_title, *_subtitle;
    UIButton *_close;
    SGRUpNextContent *_content;
    UIView *_grabber;
}

- (instancetype)init {
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGRNeutralField();
    _grabber = [UIView new];
    _grabber.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.3];
    _grabber.layer.cornerRadius = 2.5;
    [self.view addSubview:_grabber];
    _title = [UILabel new];
    _title.text = @"Up Next";
    _title.font = SGRFont(UIFontTextStyleTitle2, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge);
    _title.textColor = SGRPrimary();
    [self.view addSubview:_title];
    _subtitle = [UILabel new];
    _subtitle.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
    _subtitle.textColor = SGRSecondary();
    [self.view addSubview:_subtitle];
    _close = [UIButton buttonWithType:UIButtonTypeSystem];
    [_close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    _close.tintColor = SGRSecondary();
    _close.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.1];
    _close.layer.cornerRadius = 16;
    [_close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    _close.accessibilityLabel = @"Close";
    [self.view addSubview:_close];
    _content = [SGRUpNextContent new];
    [self.view addSubview:_content.view];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat top = self.view.safeAreaInsets.top;
    _grabber.frame = CGRectMake((CGRectGetWidth(bounds) - 36) / 2, top + 6, 36, 5);
    _title.frame = CGRectMake(SGRSideMargin, top + 20, CGRectGetWidth(bounds) - 2 * SGRSideMargin - 44, 34);
    _subtitle.frame = CGRectMake(SGRSideMargin, top + 54, CGRectGetWidth(bounds) - 2 * SGRSideMargin - 44, 18);
    _close.frame = CGRectMake(CGRectGetWidth(bounds) - SGRSideMargin - 32, top + 22, 32, 32);
    CGFloat head = top + 80;
    _content.view.frame = CGRectMake(0, head, CGRectGetWidth(bounds), MAX(0, CGRectGetHeight(bounds) - head - self.view.safeAreaInsets.bottom));
    _subtitle.text = _content.view.window ? nil : @"The tracks ahead and behind the one playing";
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_content reload];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

static __weak UIViewController *sg_presented;

void SGRUpNextPresent(void) {
    UIViewController *top = SGTopController();
    if (!top || sg_presented) return;
    SGRUpNextPanel *panel = [SGRUpNextPanel new];
    UISheetPresentationController *sheet = panel.sheetPresentationController;
    sheet.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
    sheet.prefersGrabberVisible = NO;
    sheet.preferredCornerRadius = 28;
    sg_presented = panel;
    [top presentViewController:panel animated:YES completion:nil];
}

#pragma mark - the queue control

@interface SGRUpNextQueueTap : NSObject
@end

@implementation SGRUpNextQueueTap
- (void)tapped:(UITapGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateEnded) SGRUpNextPresent();
}
@end

static SGRUpNextQueueTap *sg_queueTap;
static char kQueueTapKey;

void SGRUpNextAttachToQueueControl(UIView *control) {
    if (!control || !SGRUpNextEnabled()) return;
    if (objc_getAssociatedObject(control, &kQueueTapKey)) return;
    if (!sg_queueTap) sg_queueTap = [SGRUpNextQueueTap new];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:sg_queueTap action:@selector(tapped:)];
    tap.cancelsTouchesInView = YES;
    tap.delaysTouchesEnded = YES;
    [control addGestureRecognizer:tap];
    objc_setAssociatedObject(control, &kQueueTapKey, tap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
