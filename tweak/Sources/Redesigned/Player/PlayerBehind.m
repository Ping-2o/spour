#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"
#import "PlayerBehind.h"

static NSString *const kAnimatedKey = @"spotifyglass.redesign.player.artworkAnimated";
static NSString *const kFullScreenKey = @"spotifyglass.redesign.player.fullScreen";
static NSString *const kCoverFullKey = @"spotifyglass.redesign.player.coverFullScreen";

#pragma mark - a switch

@implementation SGRBehindSwitch {
    UILabel *_label;
    UISwitch *_toggle;
    void (^_flipped)(BOOL);
}

- (instancetype)initWithTitle:(NSString *)title flipped:(void (^)(BOOL on))flipped {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _flipped = [flipped copy];
    _label = [UILabel new];
    _label.text = title;
    _label.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge);
    _label.textColor = SGRPrimary();
    [self addSubview:_label];
    _toggle = [UISwitch new];
    _toggle.onTintColor = SGRAccent();
    [_toggle addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_toggle];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = title;
    return self;
}

- (BOOL)on {
    return _toggle.isOn;
}

- (void)setOn:(BOOL)on {
    _toggle.on = on;
    self.accessibilityValue = on ? @"On" : @"Off";
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = CGRectGetHeight(self.bounds), width = CGRectGetWidth(self.bounds);
    CGSize toggle = [_toggle sizeThatFits:CGSizeZero];
    _toggle.frame = CGRectMake(width - toggle.width, (height - toggle.height) / 2, toggle.width, toggle.height);
    _label.frame = CGRectMake(0, 0, MAX(0, width - toggle.width - 8), height);
}

- (void)changed {
    [self setOn:_toggle.isOn];
    if (_flipped) _flipped(_toggle.isOn);
}

- (BOOL)accessibilityActivate {
    [_toggle setOn:!_toggle.isOn animated:YES];
    [self changed];
    return YES;
}

@end

#pragma mark - a link

@implementation SGRBehindLink {
    UILabel *_title, *_value;
    UIImageView *_chevron;
}

- (instancetype)initWithTitle:(NSString *)title {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _title = [UILabel new];
    _title.text = title;
    _title.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge);
    _title.textColor = SGRPrimary();
    [self addSubview:_title];
    _value = [UILabel new];
    _value.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
    _value.textColor = SGRSecondary();
    _value.textAlignment = NSTextAlignmentRight;
    [self addSubview:_value];
    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = SGRTertiary();
    _chevron.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_chevron];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = title;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)setValue:(NSString *)value {
    _value.text = value;
    self.accessibilityValue = value;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = CGRectGetHeight(self.bounds), width = CGRectGetWidth(self.bounds);
    _chevron.frame = CGRectMake(width - 12, (height - 16) / 2, 8, 16);
    CGSize value = [_value sizeThatFits:CGSizeMake(width, height)];
    _value.frame = CGRectMake(width - 20 - value.width, 0, value.width, height);
    _title.frame = CGRectMake(0, 0, MAX(0, CGRectGetMinX(_value.frame) - 8), height);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.5 : 1;
}

@end

#pragma mark - the modes

@implementation SGRBehindModes {
    NSArray<UIButton *> *_buttons;
    NSInteger _selected;
    void (^_picked)(NSInteger);
}

- (instancetype)init {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSInteger index = 0; index < 3; index++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        button.tag = index;
        button.titleLabel.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge);
        button.layer.cornerRadius = 14;
        button.layer.cornerCurve = kCACornerCurveContinuous;
        [button addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:button];
        [buttons addObject:button];
    }
    _buttons = buttons;
    [self paint];
    return self;
}

- (void)select:(NSInteger)index {
    _selected = MAX(0, MIN((NSInteger)_buttons.count - 1, index));
    [self paint];
}

- (void)paint {
    NSArray *names = @[@"Cover", @"Lyrics", @"Mixer"];
    [_buttons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger index, BOOL *stop) {
        [button setTitle:names[index] forState:UIControlStateNormal];
        BOOL on = (NSInteger)index == self->_selected;
        button.backgroundColor = on ? [SGRAccent() colorWithAlphaComponent:0.28] : [UIColor colorWithWhite:1 alpha:0.08];
        [button setTitleColor:on ? SGRAccent() : SGRSecondary() forState:UIControlStateNormal];
    }];
}

- (void)tapped:(UIButton *)button {
    [self select:button.tag];
    if (self.picked) self.picked(button.tag);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    CGFloat each = (width - 16) / MAX(1, _buttons.count);
    [_buttons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger index, BOOL *stop) {
        button.frame = CGRectMake(index * (each + 8), 0, each, height);
    }];
}

- (void)setPicked:(void (^)(NSInteger))picked {
    _picked = [picked copy];
}

- (void (^)(NSInteger))picked {
    return _picked;
}

@end

#pragma mark - the artwork's switches

@implementation SGRBehindArtworkSwitches {
    SGRBehindSwitch *_animated, *_fullScreen, *_coverFull;
    SGRBehindLink *_shader;
    void (^_openShaders)(void);
}

- (instancetype)init {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.axis = UILayoutConstraintAxisVertical;
    self.spacing = 6;
    __weak SGRBehindArtworkSwitches *weakSelf = self;
    _animated = [[SGRBehindSwitch alloc] initWithTitle:@"Animated artwork" flipped:^(BOOL on) {
        SGSetEnabled(kAnimatedKey, on);
        [weakSelf refresh];
    }];
    _fullScreen = [[SGRBehindSwitch alloc] initWithTitle:@"Full screen player" flipped:^(BOOL on) {
        SGSetEnabled(kFullScreenKey, on);
        [weakSelf refresh];
    }];
    _coverFull = [[SGRBehindSwitch alloc] initWithTitle:@"Cover fills the screen" flipped:^(BOOL on) {
        SGSetEnabled(kCoverFullKey, on);
        [weakSelf refresh];
    }];
    _shader = [[SGRBehindLink alloc] initWithTitle:@"Shader"];
    [_shader addTarget:self action:@selector(shaderTapped) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *view in @[_animated, _fullScreen, _coverFull, _shader]) {
        [self addArrangedSubview:view];
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [view.heightAnchor constraintEqualToConstant:44].active = YES;
    }
    [self refresh];
    return self;
}

- (void)setOpenShaders:(void (^)(void))openShaders {
    _openShaders = [openShaders copy];
}

- (void (^)(void))openShaders {
    return _openShaders;
}

- (NSString *)pick {
    return _shader.accessibilityValue ?: @"Automatic";
}

- (void)setPick:(NSString *)pick {
    [_shader setValue:pick ?: @"Automatic"];
}

- (BOOL)coverFull {
    return _coverFull.on;
}

- (void)refresh {
    [_animated setOn:SGEnabled(kAnimatedKey)];
    [_fullScreen setOn:SGEnabled(kFullScreenKey)];
    [_coverFull setOn:SGHidden(kCoverFullKey)];
}

- (void)shaderTapped {
    if (_openShaders) _openShaders();
}

@end

#pragma mark - the sheet

@implementation SGRBehindSheet {
    SGRCoverItem *_item;
    UILabel *_heading, *_name;
    UIButton *_more;
    SGRBehindModes *_modes;
    UIView *_content;
    SGRBehindArtworkSwitches *_switches;
    NSInteger _showing;
    NSTimer *_recheck;
}

- (instancetype)initWithItem:(SGRCoverItem *)item {
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    _item = item;
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    return self;
}

- (void)dealloc {
    [_recheck invalidate];
}

- (UILabel *)label:(NSString *)text color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.textColor = color;
    label.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge);
    return label;
}

- (UIView *)circle:(UIView *)view {
    view.layer.cornerRadius = CGRectGetWidth(view.bounds) / 2;
    view.clipsToBounds = YES;
    return view;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    _heading = [self label:_item.album ?: @"Now playing" color:SGRSecondary()];
    _name = [self label:_item.title ?: @"" color:SGRPrimary()];
    _name.font = SGRFont(UIFontTextStyleTitle2, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge);
    _more = [UIButton buttonWithType:UIButtonTypeSystem];
    [_more setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
    _more.tintColor = SGRPrimary();
    [_more addTarget:self action:@selector(moreTapped) forControlEvents:UIControlEventTouchUpInside];
    _modes = [SGRBehindModes new];
    __weak SGRBehindSheet *weakSelf = self;
    _modes.picked = ^(NSInteger index) { [weakSelf show:index]; };
    _switches = [SGRBehindArtworkSwitches new];
    _content = [UIView new];
    _content.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    _content.layer.cornerRadius = 16;
    for (UIView *view in @[_heading, _name, _more, _modes, _switches, _content]) [self.view addSubview:view];
    _recheck = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(refresh) userInfo:nil repeats:YES];
    [self show:0];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_recheck fire];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [_recheck invalidate];
}

- (BOOL)drawsShader {
    return NO;
}

- (NSString *)nameLine {
    return _item.artist.length ? [NSString stringWithFormat:@"%@ - %@", _item.title, _item.artist] : _item.title;
}

- (void)refresh {
    [_switches refresh];
    _name.text = [self nameLine];
}

- (void)changed {
    [self refresh];
}

- (void)show:(NSInteger)mode {
    _showing = mode;
    [_modes select:mode];
    NSArray *words = @[@"The cover as it is drawn now.", @"The lyrics stage.", @"The stem mixer."];
    UILabel *line = (UILabel *)[_content viewWithTag:99];
    if (!line) {
        line = [self label:@"" color:SGRSecondary()];
        line.tag = 99;
        line.numberOfLines = 0;
        [_content addSubview:line];
    }
    line.text = mode < (NSInteger)words.count ? words[mode] : nil;
    [self.view setNeedsLayout];
}

- (void)modePicked:(NSInteger)mode {
    [self show:mode];
}

- (void)openShaders {
    [self changed];
}

- (NSArray<UIMenuElement *> *)moreItems {
    __weak SGRBehindSheet *weakSelf = self;
    UIAction *close = [UIAction actionWithTitle:@"Close" image:[UIImage systemImageNamed:@"xmark"] identifier:nil handler:^(UIAction *action) {
        [weakSelf close];
    }];
    return @[close];
}

- (void)moreTapped {
    UIMenu *menu = [UIMenu menuWithChildren:[self moreItems]];
    _more.menu = menu;
    _more.showsMenuAsPrimaryAction = YES;
    [_more sendActionsForControlEvents:UIControlEventTouchUpInside];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = CGRectGetWidth(self.view.bounds), top = self.view.safeAreaInsets.top + 16;
    _heading.frame = CGRectMake(20, top, width - 60, 20);
    _name.frame = CGRectMake(20, top + 22, width - 80, 32);
    _more.frame = CGRectMake(width - 52, top + 18, 36, 36);
    _modes.frame = CGRectMake(20, top + 64, width - 40, 28);
    _switches.frame = CGRectMake(20, top + 104, width - 40, 4 * 44 + 3 * 6);
    CGFloat contentTop = top + 104 + 4 * 44 + 3 * 6 + 16;
    _content.frame = CGRectMake(20, contentTop, width - 40, MAX(0, CGRectGetHeight(self.view.bounds) - contentTop - self.view.safeAreaInsets.bottom - 20));
    [self circle:_more];
    _content.subviews.firstObject.frame = CGRectInset(_content.bounds, 16, 16);
}

@end

#pragma mark - presenting it

void SGRBehindPresent(void) {
    SPTPlayerState *state = SGPlayerState();
    SGRCoverItem *item = [SGRCoverItem new];
    item.kind = @"track";
    item.title = state.track.trackTitle;
    item.artist = state.track.artistName;
    item.still = SGRNowPlayingArtwork(NULL, NULL);
    item.track = state.track;
    item.trackID = SGURIString(state.track.URI);
    SGRBehindSheet *sheet = [[SGRBehindSheet alloc] initWithItem:item];
    [SGTopController() presentViewController:sheet animated:YES completion:nil];
}
