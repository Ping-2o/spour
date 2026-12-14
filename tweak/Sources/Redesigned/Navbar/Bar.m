// The redesign's own tab bar: see Bar.h. Ported from Chroma's SGRCustomBar, SGRBarTabView,
// SGRBarTouchWatcher, SGRBarTouchTracker and SGRBarTabContent; the members come from
// 01-core-dylib-members.md and the tab bar copy from 01-core-dylib-strings.md. The plan struct is
// named here (SGRBarPlan) where Chroma returns a pointer to an anonymous one.
#import "Core/SGCore.h"
#import "Bar.h"
#import "BarSelection.h"
#import "BarIslands.h"
#import "BarSwipe.h"
#import "Redesigned/Visualizer/BarShader.h"
#import "Redesigned/Visualizer/VisualizerKeys.h"
#import "Navbar.h"
#import "Redesigned/Kit/SGRGlass.h"
#import "Redesigned/Kit/SGRTokens.h"
#import "Settings/SGPage.h"

static const CGFloat kSGRRowHeight = 49;
static const CGFloat kSGRTabIcon = 24;
static const CGFloat kSGRIslandRadius = 24;
static char kGlassKey;
static char kChromeFilmKey;

// One film carries both Appearance keys: the tab bar glass colour Chroma stores (#AARRGGBB) and
// the chrome tone, read here as a black veil over it (0 leaves it as drawn, 1 is black; clamped).
// A tone over a colour is composited first, so a single view shows both.
static UIColor *chromeFilmColor(void) {
    UIColor *color = SGRTabBarGlassColor();
    CGFloat tone = MAX(0, MIN(1, SGRChromeTone()));
    if (tone <= 0) return color;
    if (!color) return [UIColor colorWithWhite:0 alpha:tone];
    CGFloat r = 0, g = 0, b = 0, a = 0;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return [UIColor colorWithWhite:0 alpha:tone];
    CGFloat outA = tone + a * (1 - tone);
    if (outA <= 0) return nil;
    CGFloat keep = a * (1 - tone) / outA;
    return [UIColor colorWithRed:r * keep green:g * keep blue:b * keep alpha:outA];
}

// The film sits over `host`'s glass and is read again on every layout, so a change picked in
// Appearance reaches the bar the next time it lays out.
static void applyChromeFilm(UIView *host) {
    if (!host) return;
    UIView *film = objc_getAssociatedObject(host, &kChromeFilmKey);
    UIColor *color = chromeFilmColor();
    if (!color) {
        film.hidden = YES;
        return;
    }
    if (!film) {
        film = [UIView new];
        film.userInteractionEnabled = NO;
        film.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        objc_setAssociatedObject(host, &kChromeFilmKey, film, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    film.backgroundColor = color;
    film.hidden = NO;
    if (film.superview != host) [host addSubview:film];
    if (!CGRectEqualToRect(film.frame, host.bounds)) film.frame = host.bounds;
}

#pragma mark - SGRBarTabContent

@implementation SGRBarTabContent
@end

#pragma mark - SGRBarTabView

@implementation SGRBarTabView {
    UIImage *_from;
    UIImage *_selectedFrom;
    UIImage *_image;
    UIImage *_selectedImage;
    BOOL _accent;
    BOOL _drawn;
    BOOL _drawnLit;
    __weak SGRBarTabView *_twin;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    [self build];
    return self;
}

- (instancetype)initAsTwin {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    [self build];
    self.userInteractionEnabled = NO;
    return self;
}

- (void)build {
    _glyph = [UIImageView new];
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.userInteractionEnabled = NO;
    [self addSubview:_glyph];

    _label = [UILabel new];
    _label.textAlignment = NSTextAlignmentCenter;
    _label.font = [UIFont systemFontOfSize:10 weight:UIFontWeightSemibold];
    _label.userInteractionEnabled = NO;
    [self addSubview:_label];

    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    _piece = -1;
}

- (void)makeTwinIn:(UIView *)host {
    if (_twin) return;
    SGRBarTabView *twin = [[SGRBarTabView alloc] initAsTwin];
    twin.tabID = _tabID;
    twin->_from = _from;
    twin->_selectedFrom = _selectedFrom;
    twin->_image = _image;
    twin->_selectedImage = _selectedImage;
    twin.label.text = _label.text;
    [host addSubview:twin];
    _twin = twin;
}

- (SGRBarTabView *)twin {
    return _twin;
}

- (void)placeAt:(CGRect)frame twin:(CGRect)twinFrame {
    _home = frame;
    _homeHeight = frame.size.height;
    self.frame = frame;
    _twin.frame = twinFrame;
}

- (void)setImage:(UIImage *)image selected:(UIImage *)selectedImage title:(NSString *)title {
    _image = image;
    _selectedImage = selectedImage;
    _label.text = title;
    self.accessibilityLabel = title;
    [self showLit];
}

- (void)setLit:(BOOL)lit {
    _lit = lit;
    [self showLit];
}

- (void)showLit {
    UIImage *image = _lit ? (_selectedImage ?: _image) : _image;
    UIColor *color = _lit ? SGRPrimary() : SGRSecondary();
    // A tab change moves the lit state from one tab to another: the glyph crossfades between the
    // filled and outline images, the label eases between the accent and the dim tone, and the
    // newly lit glyph gives a small spring pop. Under Reduce Motion all of it lands at once.
    BOOL changed = _drawn && _drawnLit != _lit;
    _drawn = YES;
    _drawnLit = _lit;
    if (changed && self.window && !SGRReduceMotion()) {
        if (image != self.glyph.image) {
            [UIView transitionWithView:self.glyph duration:0.22 options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionAllowUserInteraction animations:^{
                self.glyph.image = image;
            } completion:nil];
        }
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
            self.label.textColor = color;
            self.label.alpha = self->_lit ? 1 : 0.72;
        } completion:nil];
        if (_lit) {
            self.glyph.transform = CGAffineTransformMakeScale(0.86, 0.86);
            [UIView animateWithDuration:0.34 delay:0 usingSpringWithDamping:0.62 initialSpringVelocity:0.5 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
                self.glyph.transform = CGAffineTransformIdentity;
            } completion:nil];
        }
    } else {
        self.glyph.image = image;
        self.label.textColor = color;
        self.label.alpha = _lit ? 1 : 0.72;
    }
    // The twin is weak and is only made once the bar has a host (makeTwinIn:), so it can be nil
    // here: hold it once and go through the accessors, which are a no-op on nil.
    SGRBarTabView *twin = self.twin;
    twin.glyph.image = image;
    twin.label.textColor = color;
    twin.label.alpha = _lit ? 1 : 0.72;
}

- (void)setPreviewing:(BOOL)previewing {
    _previewing = previewing;
    // Chroma swells the previewed tab by (width + extra)/width, extra 14.15 (16 when lit).
    CGFloat width = MAX(1, CGRectGetWidth(self.bounds));
    CGFloat extra = _lit ? 16 : 14.15;
    CGFloat scale = previewing ? (width + extra) / width : 1;
    void (^change)(void) = ^{
        self.transform = scale == 1 ? CGAffineTransformIdentity : CGAffineTransformMakeScale(scale, scale);
        self->_twin.transform = self.transform;
    };
    if (SGRReduceMotion()) change(); else SGRAnimate(SGRMotionPress, change, nil);
}

- (void)setHeld:(BOOL)held {
    _held = held;
    CGFloat alpha = held ? 0.6 : 1;
    if (SGRReduceMotion()) {
        self.alpha = alpha;
    } else {
        SGRAnimate(SGRMotionFade, ^{ self.alpha = alpha; }, nil);
    }
    _twin.alpha = alpha;
}

- (void)setShowsLabel:(BOOL)showsLabel {
    _showsLabel = showsLabel;
    _label.hidden = !showsLabel;
    _twin.label.hidden = !showsLabel;
}

- (void)setAlpha:(CGFloat)alpha {
    [super setAlpha:alpha];
    _twin.alpha = alpha;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat iconTop = MAX(0, (CGRectGetHeight(bounds) - kSGRTabIcon - 14) / 2);
    _glyph.frame = CGRectMake((CGRectGetWidth(bounds) - kSGRTabIcon) / 2, iconTop, kSGRTabIcon, kSGRTabIcon);
    _label.frame = CGRectMake(0, CGRectGetMaxY(_glyph.frame), CGRectGetWidth(bounds), 14);
    
}

- (BOOL)accessibilityActivate {
    [self.bar activateTabID:_tabID];
    return YES;
}

@end

#pragma mark - touch

@implementation SGRBarTouchWatcher

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
}

- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)recognizer {
    return NO;
}

- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)recognizer {
    return NO;
}

@end

@implementation SGRBarTouchTracker {
    UITouch *_touch;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _touch = touches.anyObject;
    if (self.state == UIGestureRecognizerStatePossible) self.state = UIGestureRecognizerStateBegan;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.state == UIGestureRecognizerStateBegan || self.state == UIGestureRecognizerStateChanged) self.state = UIGestureRecognizerStateChanged;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.state != UIGestureRecognizerStatePossible) self.state = UIGestureRecognizerStateEnded;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.state != UIGestureRecognizerStatePossible) self.state = UIGestureRecognizerStateCancelled;
    else [super touchesCancelled:touches withEvent:event];
}

- (CGPoint)locationInView:(UIView *)view {
    if (!_touch) return [super locationInView:view];
    return [_touch locationInView:view];
}

- (void)reset {
    _touch = nil;
    [super reset];
}

// Tracking begins on touch down; it must neither stop the hold from firing nor be stopped by it.
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)recognizer {
    return NO;
}

- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)recognizer {
    return NO;
}

@end

#pragma mark - SGRCustomBar

@interface SGRCustomBar () <UIGestureRecognizerDelegate>
@end

@implementation SGRCustomBar {
    UIVisualEffectView *_container;
    UIView *_tabRow;
    SGRBarSelection *_sel;
    SGRBarIslands *_islands;
    SGRBarSwipe *_swipe;
    SGRBarShader *_shader;
    UISwipeGestureRecognizer *_swipeLeft;
    UISwipeGestureRecognizer *_swipeRight;
    UISwipeGestureRecognizer *_swipeUp;
    NSMutableDictionary<NSString *, SGRBarTabView *> *_tabViews;
    NSMutableArray<SGRBarTabView *> *_spareTabViews;
    NSMutableArray<SGRBarTabView *> *_goneTabViews;
    SGRBarLayout *_layout;
    SGRBarLayout *_drawn;
    NSArray<NSString *> *_known;
    NSDictionary<NSString *, SGRBarTabContent *> *_content;
    SGRBarState *_ex;
    SGRBarState *_co;
    NSArray<NSString *> *_exTabs;
    NSArray<NSString *> *_coTabs;
    NSInteger _exLit;
    NSInteger _coLit;
    unsigned int _exLabels;
    unsigned int _coLabels;
    CGFloat _exWidths[SGRBarMaxTabs];
    CGFloat _coWidths[SGRBarMaxTabs];
    NSString *_selectedTabID;
    BOOL _hasTrack;
    BOOL _hiddenByPage;
    BOOL _hiddenByKeyboard;
    BOOL _heldOpen;
    BOOL _contracted;
    __weak id<SGRCustomBarDelegate> _delegate;
    SGRBarTouchTracker *_tracker;
    UILongPressGestureRecognizer *_hold;
    NSString *_downID;
    NSString *_hoverID;
    NSString *_lastTapID;
    NSInteger _downElement;
    NSInteger _heldAction;
    CGPoint _downPoint;
    BOOL _scrubbing;
    BOOL _held;
    CFTimeInterval _lastTapAt;
    UISelectionFeedbackGenerator *_tick;
    UIImpactFeedbackGenerator *_thud;
    UIImpactFeedbackGenerator *_soft;
    SGRBarInput _inEx;
    SGRBarInput _inCo;
    SGRBarPlan _planEx;
    SGRBarPlan _planCo;
    BOOL _planned;
    BOOL _statesChanged;
    BOOL _needsApply;
    unsigned long long _replans;
    unsigned long long _applies;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    _container = SGGlassFor(self, &kGlassKey);
    _container.userInteractionEnabled = NO;

    _tabRow = [[UIView alloc] initWithFrame:CGRectZero];
    _tabRow.userInteractionEnabled = NO;
    [self addSubview:_tabRow];

    _tabViews = [NSMutableDictionary dictionary];
    _spareTabViews = [NSMutableArray array];
    _goneTabViews = [NSMutableArray array];
    _content = @{};
    _exTabs = @[];
    _coTabs = @[];
    _exLit = -1;
    _coLit = -1;
    _downElement = -1;
    _heldAction = -1;

    _sel = [SGRBarSelection selectionInBar:self content:self tabRow:_tabRow];

    // The bar's islands are its own glass, one shape per island, instead of one pane across the
    // whole row; the pane stays for a state with no islands.
    _islands = [[SGRBarIslands alloc] initIn:self effect:nil];
    [_islands addBoxesTo:self];

    // The swipe steps between the tabs; the capsule's own swipe belongs to the mini player.
    _swipe = [SGRBarSwipe new];
    __weak typeof(self) weakSelf = self;
    _swipe.other = ^(NSInteger direction) {
        SGRCustomBar *bar = weakSelf;
        [bar stepTab:(direction & (NSInteger)UISwipeGestureRecognizerDirectionRight) ? 1 : -1];
    };
    _swipeLeft = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)];
    _swipeLeft.direction = UISwipeGestureRecognizerDirectionLeft;
    _swipeLeft.delegate = _swipe;
    _swipeLeft.cancelsTouchesInView = NO;
    [self addGestureRecognizer:_swipeLeft];
    _swipeRight = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)];
    _swipeRight.direction = UISwipeGestureRecognizerDirectionRight;
    _swipeRight.delegate = _swipe;
    _swipeRight.cancelsTouchesInView = NO;
    [self addGestureRecognizer:_swipeRight];
    _swipeUp = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)];
    _swipeUp.direction = UISwipeGestureRecognizerDirectionUp;
    _swipeUp.delegate = _swipe;
    _swipeUp.cancelsTouchesInView = NO;
    [self addGestureRecognizer:_swipeUp];

    _tracker = [SGRBarTouchTracker new];
    _tracker.delegate = self;
    // Without this target the tracker only watched: every tap died on the bar and no tab was
    // ever picked (device report: taps on Home/Search/Your Library did nothing).
    [_tracker addTarget:self action:@selector(tracked:)];
    // The tracker begins on touch down; it must not cancel the touches the hold and the tab
    // views still want.
    _tracker.cancelsTouchesInView = NO;
    [self addGestureRecognizer:_tracker];

    _hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)];
    _hold.delegate = self;
    _hold.minimumPressDuration = 0.45;
    _hold.delaysTouchesBegan = NO;
    [self addGestureRecognizer:_hold];

    _tick = [UISelectionFeedbackGenerator new];
    _thud = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
    _soft = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight];
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_sel setShown:self.window != nil];
    if (self.window) [self setNeedsLayout];
}

#pragma mark - what it shows

- (SGRBarLayout *)layout { return _layout; }
- (NSString *)selectedTabID { return _selectedTabID; }
- (BOOL)hasTrack { return _hasTrack; }
- (UIView *)capsule { return nil; }
- (BOOL)isContracted { return _contracted; }
- (id<SGRCustomBarDelegate>)delegate { return _delegate; }

- (void)setDelegate:(id<SGRCustomBarDelegate>)delegate {
    _delegate = delegate;
}

// The stored entries are the source of truth for now: one island with every tab, the capsule in
// its row. The editor's richer layout (BarModel.h) can be saved here when the canvas editor lands.
- (void)resolveLayout {
    NSMutableArray<NSString *> *tabs = [NSMutableArray array];
    for (NSDictionary *entry in SGRNavbarLayout()) {
        NSString *ident = entry[SGRNavbarID];
        if (![ident isKindOfClass:NSString.class] || [entry[SGRNavbarHidden] boolValue]) continue;
        if ([tabs containsObject:ident]) continue;
        if (tabs.count >= SGRBarMaxTabs) break;
        [tabs addObject:ident];
    }
    if (!tabs.count) [tabs addObjectsFromArray:_known ?: _content.allKeys];
    NSMutableArray<NSArray<NSString *> *> *groups = [NSMutableArray array];
    if (SGFlag(SGRKeyNavbarSeparateLast, NO) && tabs.count > 1) {
        [groups addObject:[tabs subarrayWithRange:NSMakeRange(0, tabs.count - 1)]];
        [groups addObject:@[tabs.lastObject]];
    } else if (tabs.count) {
        [groups addObject:tabs];
    }
    SGRBarState *state = [[SGRBarState alloc] initWithGroups:groups
                                                 capsuleSlot:tabs.count ? 0 : -1
                                                       parts:@[]
                                                      artist:-1
                                                    progress:-1];
    NSMutableDictionary<NSString *, NSString *> *labels = [NSMutableDictionary dictionary];
    BOOL hide = SGFlag(SGRKeyNavbarHideLabels, YES);
    for (NSString *tabID in tabs) labels[tabID] = hide ? @"" : tabID;
    SGRBarLayout *layout = [[SGRBarLayout alloc] initWithExpanded:state contracted:nil capsule:nil tabLabels:labels gestures:@{}];
    [self layoutDidChange:layout];
}

- (void)rederive {
    _ex = [_layout stateFor:SGRBarKindExpanded selectedTab:_selectedTabID];
    _co = [_layout stateFor:SGRBarKindContracted selectedTab:_selectedTabID];
    _exTabs = _ex.tabs;
    _coTabs = _co.tabs;
    _exLit = _selectedTabID ? [_exTabs indexOfObject:_selectedTabID] : -1;
    _coLit = _selectedTabID ? [_coTabs indexOfObject:_selectedTabID] : -1;
    _statesChanged = YES;
    _planned = NO;
}

- (void)measureLabels {
    NSUInteger count = MIN(_exTabs.count, SGRBarMaxTabs);
    for (NSUInteger i = 0; i < count; i++) {
        SGRBarTabView *view = _tabViews[_exTabs[i]];
        _exWidths[i] = view ? ceil([view.label sizeThatFits:CGSizeMake(CGFLOAT_MAX, 14)].width) : 0;
    }
    _exLabels = 0;
    for (NSUInteger i = 0; i < count; i++) if (_exWidths[i] > 1) _exLabels |= 1u << i;
    memcpy(_coWidths, _exWidths, sizeof(_exWidths));
    _coLabels = _exLabels;
}

- (void)syncTabViews {
    NSMutableSet<NSString *> *wanted = [NSMutableSet setWithArray:_exTabs];
    [wanted addObjectsFromArray:_coTabs];

    for (NSString *tabID in _tabViews.allKeys) {
        if ([wanted containsObject:tabID]) continue;
        SGRBarTabView *view = _tabViews[tabID];
        [view removeFromSuperview];
        [_goneTabViews addObject:view];
        [_tabViews removeObjectForKey:tabID];
    }
    for (NSString *tabID in wanted) {
        SGRBarTabContent *content = _content[tabID];
        SGRBarTabView *view = _tabViews[tabID];
        if (!view) {
            view = [[SGRBarTabView alloc] initWithFrame:CGRectZero];
            view.bar = self;
            view.tabID = tabID;
            [_tabRow addSubview:view];
            _tabViews[tabID] = view;
        }
        [view setImage:content.image selected:content.selectedImage title:content.title ?: tabID];
        view.showsLabel = [_layout showsLabelForTab:tabID byDefault:YES];
    }
    [_goneTabViews removeAllObjects];
    _known = _exTabs;
    [self measureLabels];
    [self syncAccessibility];
}

- (void)setTabs:(NSArray<SGRBarTabContent *> *)tabs {
    NSMutableDictionary<NSString *, SGRBarTabContent *> *content = [NSMutableDictionary dictionary];
    for (SGRBarTabContent *tab in tabs) if (tab.tabID.length) content[tab.tabID] = tab;
    _content = content;
    // Every pass re-reads the layout keys (separate last tab, labels), so a switch applies at once.
    [self resolveLayout];
    [self rederive];
    [self syncTabViews];
    _needsApply = YES;
    [self setNeedsLayout];
}

- (void)setSelectedTabID:(NSString *)tabID animated:(BOOL)animated {
    if (tabID == _selectedTabID || [tabID isEqualToString:_selectedTabID]) return;
    NSInteger was = _exLit;
    _selectedTabID = [tabID copy];
    _exLit = tabID ? [_exTabs indexOfObject:tabID] : -1;
    if (_shader && was != _exLit) [_shader noteTabFrom:was to:_exLit];
    _coLit = tabID ? [_coTabs indexOfObject:tabID] : -1;
    for (NSUInteger i = 0; i < _exTabs.count; i++) _tabViews[_exTabs[i]].lit = (NSInteger)i == _exLit;
    if (animated) {
        [_sel restAt:[self collapsedFrameAt:_exLit]];
    } else {
        [_sel lensTo:[self collapsedFrameAt:_exLit]];
    }
    [self syncAccessibility];
}

- (NSInteger)shownIndexOf:(NSString *)tabID {
    if (!tabID) return -1;
    return (NSInteger)[(_contracted ? _coTabs : _exTabs) indexOfObject:tabID];
}

- (void)setHasTrack:(BOOL)hasTrack animated:(BOOL)animated {
    if (_hasTrack == hasTrack) return;
    _hasTrack = hasTrack;
    _needsApply = YES;
    if (animated) [self morphAnimated:YES]; else [self setNeedsLayout];
}

- (void)layoutDidChange:(SGRBarLayout *)layout {
    _layout = layout ?: _layout;
    [self rederive];
    [self syncTabViews];
    _needsApply = YES;
    [self setNeedsLayout];
}

- (void)setLayout:(SGRBarLayout *)layout animated:(BOOL)animated {
    [self layoutDidChange:layout];
    if (animated) [self morphAnimated:YES];
}

- (void)shrinksDidChange {
    _needsApply = YES;
    [self setNeedsLayout];
}

- (void)glassDidChange {
    [self setNeedsLayout];
}

#pragma mark - the plan

- (SGRBarInput)inputContracted:(BOOL)contracted {
    SGRBarInput input = {0};
    CGRect bounds = self.bounds;
    UIEdgeInsets safe = self.safeAreaInsets;
    NSArray<NSString *> *tabs = contracted ? _coTabs : _exTabs;
    input.size = bounds.size;
    input.safeBottom = safe.bottom;
    input.safeLeading = safe.left;
    input.safeTrailing = safe.right;
    input.compactHeight = CGRectGetHeight(bounds) < 120;
    input.contracted = contracted;
    input.hasTrack = _hasTrack;
    input.edit = _heldOpen;
    input.selected = contracted ? _coLit : _exLit;
    input.labels = contracted ? _coLabels : _exLabels;
    memcpy(input.labelWidths, contracted ? _coWidths : _exWidths, sizeof(input.labelWidths));
    if (tabs.count > SGRBarMaxTabs) input.labels &= (1u << SGRBarMaxTabs) - 1;
    return input;
}

static BOOL inputEqual(SGRBarInput a, SGRBarInput b) {
    if (!CGSizeEqualToSize(a.size, b.size) || a.safeBottom != b.safeBottom || a.safeLeading != b.safeLeading
        || a.safeTrailing != b.safeTrailing || a.compactHeight != b.compactHeight || a.contracted != b.contracted
        || a.hasTrack != b.hasTrack || a.edit != b.edit || a.selected != b.selected || a.labels != b.labels) return NO;
    for (NSUInteger i = 0; i < SGRBarMaxTabs; i++) if (a.labelWidths[i] != b.labelWidths[i]) return NO;
    return YES;
}

// Equal islands across the row, each tab an equal share of its island, the capsule taking its
// share of the row when it stands there. Chroma's exact widths are its own; the arithmetic here
// keeps the invariants its plan struct holds: at most six of each, frames inside the row.
void SGRBarComputePlan(SGRBarPlan *plan, SGRBarState *state, SGRBarInput input, BOOL contracted) {
    memset(plan, 0, sizeof(*plan));
    NSArray<NSArray<NSString *> *> *groups = state.groups;
    CGFloat width = input.size.width - input.safeLeading - input.safeTrailing;
    CGFloat rowHeight = contracted ? kSGRRowHeight - 8 : kSGRRowHeight;
    CGFloat rowBottom = input.size.height - input.safeBottom;
    plan->rowTop = rowBottom - rowHeight;
    plan->capsuleShown = input.hasTrack;
    plan->fits = width > 40 && groups.count > 0;

    NSUInteger islandCount = MIN(groups.count, SGRBarMaxIslands);
    plan->islandCount = (unsigned char)islandCount;
    CGFloat islandWidth = islandCount ? width / islandCount : width;
    NSUInteger tabIndex = 0;
    for (NSUInteger i = 0; i < islandCount && tabIndex < SGRBarMaxTabs; i++) {
        NSArray<NSString *> *group = groups[i];
        CGFloat x = input.safeLeading + i * islandWidth;
        plan->islandFrames[i] = CGRectMake(x, plan->rowTop, islandWidth, rowHeight);
        plan->islandRadius[i] = kSGRIslandRadius;
        plan->islandFirstTab[i] = (unsigned char)tabIndex;
        NSUInteger count = MIN(group.count, SGRBarMaxTabs - tabIndex);
        plan->islandTabCount[i] = (unsigned char)count;
        CGFloat tabWidth = count ? islandWidth / count : islandWidth;
        for (NSUInteger j = 0; j < count; j++, tabIndex++) {
            plan->tabFrames[tabIndex] = CGRectMake(x + j * tabWidth, plan->rowTop, tabWidth, rowHeight);
            plan->tabIsland[tabIndex] = (signed char)i;
            plan->tabLabel[tabIndex] = (input.labels >> tabIndex) & 1;
        }
        if (i + 1 < islandCount && plan->separatorCount < SGRBarMaxTabs) {
            plan->separatorFrames[plan->separatorCount] = CGRectMake(x + islandWidth - 0.5, plan->rowTop + 14, 1, rowHeight - 28);
            plan->separatorAfterRow[plan->separatorCount] = (unsigned char)i;
            plan->separatorCount++;
        }
    }
    plan->tabCount = (unsigned char)tabIndex;

    if (plan->capsuleShown && tabIndex) {
        CGFloat capsuleWidth = MIN(width * (contracted ? 0.6 : 0.4), 220);
        plan->capsule = CGRectMake(CGRectGetMaxX(plan->islandFrames[islandCount - 1]) - capsuleWidth, plan->rowTop, capsuleWidth, rowHeight);
        plan->capsuleRadius = rowHeight / 2;
        plan->capsuleInRow = YES;
    }

    if (input.selected >= 0 && input.selected < (NSInteger)tabIndex) {
        plan->selection = CGRectInset(plan->tabFrames[input.selected], 3, 5);
    } else if (tabIndex) {
        plan->selection = CGRectInset(plan->tabFrames[0], 3, 5);
    }
    plan->covered = input.size.height - plan->rowTop;
}

- (BOOL)replanIfNeeded {
    SGRBarInput ex = [self inputContracted:NO];
    SGRBarInput co = [self inputContracted:YES];
    if (_planned && !_needsApply && inputEqual(ex, _inEx) && inputEqual(co, _inCo)) return NO;
    _inEx = ex;
    _inCo = co;
    SGRBarComputePlan(&_planEx, _ex, ex, NO);
    SGRBarComputePlan(&_planCo, _co, co, YES);
    _planned = YES;
    _needsApply = NO;
    _replans++;
    return YES;
}

- (const SGRBarPlan *)plan {
    return _contracted ? &_planCo : &_planEx;
}

- (NSArray<NSString *> *)shownTabs {
    return _contracted ? _coTabs : _exTabs;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    // The glass is the row, not the home indicator's inset under it.
    _container.frame = CGRectMake(0, CGRectGetHeight(self.bounds) - self.safeAreaInsets.bottom - kSGRRowHeight,
                                  CGRectGetWidth(self.bounds), kSGRRowHeight);
    SGShapeGlass(_container, MIN(28, kSGRRowHeight / 2), NO);
    _tabRow.frame = self.bounds;
    [self replanIfNeeded];
    [self applyPlan];
    applyChromeFilm(_container.contentView);
    for (NSUInteger i = 0; i < SGRBarMaxIslands; i++) applyChromeFilm([_islands boxOfPiece:(NSInteger)i]);
    [self syncShader];
    [self placeShader];
}

- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange];
    _needsApply = YES;
    [self setNeedsLayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    if ([self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previous]) {
        for (SGRBarTabView *view in _tabViews.allValues) [view showLit];
    }
    [self setNeedsLayout];
}

#pragma mark - drawing

- (unsigned int)bitOf:(NSString *)tabID {
    NSInteger index = [_exTabs indexOfObject:tabID];
    return index == NSNotFound || index < 0 || index >= 32 ? 0 : 1u << index;
}

- (void)leaveGhostOf:(SGRBarTabView *)tab accent:(BOOL)accent lens:(CGRect)lens {
    if (!tab) return;
    SGRBarTabView *ghost = [[SGRBarTabView alloc] initAsTwin];
    ghost.frame = tab.frame;
    ghost.alpha = 0.4;
    [_tabRow addSubview:ghost];
    [_goneTabViews addObject:ghost];
    [UIView animateWithDuration:0.25 animations:^{
        ghost.alpha = 0;
    } completion:^(BOOL finished) {
        [ghost removeFromSuperview];
        [self->_goneTabViews removeObject:ghost];
    }];
}

- (void)applyPlan {
    [self apply:0 travel:NO];
}

- (void)apply:(unsigned long long)changed travel:(BOOL)travel {
    const SGRBarPlan *plan = self.plan;
    [_sel veilTo:self.bounds.size];
    [self applyIslands:plan travel:travel];
    [self applyCapsule:plan parts:0];
    _applies++;

    NSArray<NSString *> *tabs = [self shownTabs];
    for (NSUInteger i = 0; i < tabs.count && i < SGRBarMaxTabs; i++) {
        SGRBarTabView *view = _tabViews[tabs[i]];
        CGRect frame = plan->tabFrames[i];
        if (!CGRectEqualToRect(view.frame, frame)) view.frame = frame;
        view.lit = (NSInteger)i == (NSInteger)(_contracted ? _coLit : _exLit);
        view.showsLabel = plan->tabLabel[i];
    }
    [_sel restAt:plan->selection];
    _drawn = _layout;
}

- (void)applyIslands:(const SGRBarPlan *)plan travel:(BOOL)travel {
    unsigned int islandTabs[SGRBarMaxIslands] = {0};
    for (NSUInteger i = 0; i < plan->islandCount; i++) islandTabs[i] = plan->islandTabCount[i];
    [_islands applyPlan:plan islandTabs:islandTabs travel:travel];
    // The islands are the bar's glass; the pane behind them is only the fade's backing then.
    _container.hidden = plan->islandCount > 0;
}

- (void)applyCapsule:(const SGRBarPlan *)plan parts:(unsigned long long)parts {
    // The mini player capsule is another slice; the row leaves its room.
}

- (void)finishMorph {
    _drawn = _layout;
}

- (void)morphAnimated:(BOOL)animated {
    [self morphAnimated:animated kind:SGRBarKindExpanded];
}

- (void)morphAnimated:(BOOL)animated kind:(SGRBarKind)kind {
    _needsApply = YES;
    if (animated) {
        SGRAnimate(SGRMotionLayout, ^{ [self layoutIfNeeded]; }, ^(BOOL finished) { [self finishMorph]; });
    } else {
        [self setNeedsLayout];
        [self layoutIfNeeded];
        [self finishMorph];
    }
}

- (void)setContracted:(BOOL)contracted animated:(BOOL)animated {
    if (_contracted == contracted) return;
    _contracted = contracted;
    _planned = NO;
    if (animated) [self morphAnimated:YES kind:contracted ? SGRBarKindContracted : SGRBarKindExpanded];
    else [self setNeedsLayout];
}

- (void)applyHidden {
    BOOL hidden = _hiddenByPage || _hiddenByKeyboard;
    self.alpha = hidden ? 0 : 1;
    self.userInteractionEnabled = !hidden;
}

- (void)setHiddenByPage:(BOOL)hidden coordinator:(id)coordinator {
    if (_hiddenByPage == hidden) return;
    _hiddenByPage = hidden;
    [UIView animateWithDuration:0.25 animations:^{ [self applyHidden]; }];
}

- (void)keyboardWillChange:(NSNotification *)note {
    CGRect end = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    BOOL covered = CGRectIntersectsRect([self convertRect:end fromView:nil], self.bounds);
    if (_hiddenByKeyboard == covered) return;
    _hiddenByKeyboard = covered;
    double duration = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    [UIView animateWithDuration:duration animations:^{ [self applyHidden]; }];
}

#pragma mark - geometry

- (CGFloat)coveredHeight {
    if (!_planned) return 0;
    return MAX(0, _planEx.covered);
}

- (CGFloat)topEdgeIn:(UIView *)view {
    if (!_planned) return 0;
    return [self convertPoint:CGPointMake(0, _planEx.rowTop) toView:view].y;
}

- (BOOL)showsCapsule {
    return _planned && _planEx.capsuleShown;
}

- (CGRect)capsuleFrameIn:(UIView *)view radius:(CGFloat *)radius shown:(BOOL *)shown {
    if (!_planned) {
        if (radius) *radius = 0;
        if (shown) *shown = NO;
        return CGRectZero;
    }
    if (radius) *radius = _planEx.capsuleRadius;
    if (shown) *shown = _planEx.capsuleShown;
    return [self convertRect:_planEx.capsule toView:view];
}

- (UIVisualEffect *)capsuleEffect { return nil; }
- (UIVisualEffect *)capsuleGlassEffect { return nil; }

#pragma mark - hand off

- (BOOL)beginHandOff {
    return ![_sel busy];
}

- (void)letPressGo {
}

- (void)endHandOff:(BOOL)done {
    if (done) [_sel settled];
}

- (void)letHeldGo {
    _held = NO;
}

- (void)landAt:(CGFloat)y {
    [_sel settled];
}

- (void)capsuleSetTint:(UIColor *)tint animated:(BOOL)animated {
}

- (void)capsuleSetPressed:(BOOL)pressed {
}

- (void)capsuleSetDragging:(BOOL)dragging {
}

#pragma mark - touching

- (NSInteger)tabAt:(CGPoint)point {
    const SGRBarPlan *plan = self.plan;
    NSInteger nearest = -1;
    CGFloat best = CGFLOAT_MAX;
    for (NSUInteger i = 0; i < plan->tabCount; i++) {
        if (CGRectContainsPoint(plan->tabFrames[i], point)) return (NSInteger)i;
        CGFloat distance = fabs(CGRectGetMidX(plan->tabFrames[i]) - point.x);
        if (distance < best) { best = distance; nearest = (NSInteger)i; }
    }
    return point.y > plan->rowTop - 20 ? nearest : -1;
}

- (NSInteger)tabNear:(CGFloat)x islandOf:(NSInteger)island {
    const SGRBarPlan *plan = self.plan;
    NSInteger nearest = -1;
    CGFloat best = CGFLOAT_MAX;
    for (NSUInteger i = 0; i < plan->tabCount; i++) {
        if (island >= 0 && plan->tabIsland[i] != island) continue;
        CGFloat distance = fabs(CGRectGetMidX(plan->tabFrames[i]) - x);
        if (distance < best) { best = distance; nearest = (NSInteger)i; }
    }
    return nearest;
}

- (NSString *)tabIDAt:(NSInteger)index {
    NSArray<NSString *> *tabs = [self shownTabs];
    return index >= 0 && index < (NSInteger)tabs.count ? tabs[(NSUInteger)index] : nil;
}

- (void)tracked:(SGRBarTouchTracker *)tracker {
    CGPoint point = [tracker locationInView:self];
    if (tracker.state == UIGestureRecognizerStateBegan) {
        _downPoint = point;
        _downElement = [self tabAt:point];
        _downID = [self tabIDAt:_downElement];
        _scrubbing = NO;
        _hoverID = _downID;
        [self lensDownAt:_downElement];
        [_tick prepare];
    } else if (tracker.state == UIGestureRecognizerStateChanged) {
        NSInteger index = [self tabAt:point];
        NSString *tabID = [self tabIDAt:index];
        if (fabs(point.x - _downPoint.x) > 8) _scrubbing = YES;
        if (tabID && ![tabID isEqualToString:_hoverID]) {
            _hoverID = tabID;
            [_soft impactOccurred];
            [self lensFollow:point from:index];
        }
    } else if (tracker.state == UIGestureRecognizerStateEnded) {
        NSInteger index = [self tabAt:point];
        [self lensUpTo:index];
        if (!_held) [self tapped:index scrubbed:_scrubbing];
        _downID = nil;
        _hoverID = nil;
    } else if (tracker.state == UIGestureRecognizerStateCancelled) {
        [self dropLens];
        _downID = nil;
        _hoverID = nil;
    }
}

- (void)held:(UILongPressGestureRecognizer *)hold {
    if (hold.state == UIGestureRecognizerStateBegan) {
        _held = YES;
        [self holdFired];
    } else if (hold.state == UIGestureRecognizerStateEnded || hold.state == UIGestureRecognizerStateCancelled || hold.state == UIGestureRecognizerStateFailed) {
        _held = NO;
        [self letHeldGo];
    }
}

- (void)holdFired {
    _heldAction = SGRBarActionModSettings;
    [_thud impactOccurred];
    [self perform:SGRBarActionModSettings phase:UIGestureRecognizerStateBegan tab:_downID];
}

- (id)actionSource {
    return self;
}

- (void)perform:(SGRBarAction)action phase:(UIGestureRecognizerState)phase {
    [self perform:action phase:phase tab:_downID];
}

- (void)perform:(SGRBarAction)action phase:(UIGestureRecognizerState)phase tab:(NSString *)tabID {
    switch (action) {
        case SGRBarActionTab:
            if (phase == UIGestureRecognizerStateEnded) [self activateTabID:tabID];
            break;
        case SGRBarActionModSettings:
            if (phase == UIGestureRecognizerStateBegan) SGOpenModSettings([self actionSource]);
            break;
        case SGRBarActionKeyboard:
            if (phase == UIGestureRecognizerStateEnded) SGLog(@"navbar: keyboard action (the search field is another slice)");
            break;
        default:
            SGLog(@"navbar: action %ld on %@ at phase %ld (needs the player slice)", (long)action, tabID, (long)phase);
            break;
    }
}

- (void)tapped:(NSInteger)index scrubbed:(BOOL)scrubbed {
    NSString *tabID = [self tabIDAt:index];
    if (!tabID) return;
    CFTimeInterval now = CACurrentMediaTime();
    _lastTapID = tabID;
    _lastTapAt = now;
    if (!scrubbed) [_tick selectionChanged];
    [self pick:tabID];
}

- (BOOL)tabActs:(NSString *)tabID {
    return [self shownTabs] && tabID && [[self shownTabs] containsObject:tabID];
}

- (void)pick:(NSString *)tabID {
    if (!tabID) return;
    BOOL again = [tabID isEqualToString:_selectedTabID];
    [_delegate customBar:self didPickTab:tabID again:again];
}

- (void)activateTabID:(NSString *)tabID {
    if (![self tabActs:tabID]) return;
    [self pick:tabID];
}

#pragma mark - the lens

- (UIView *)lensView { return _sel.lens; }
- (BOOL)lensBusy { return _sel.busy; }
- (void)dropLens { [_sel drop]; }

- (void)previewTabs {
    for (NSString *tabID in _tabViews) _tabViews[tabID].previewing = [tabID isEqualToString:_hoverID];
}

- (CGRect)collapsedFrameAt:(NSInteger)index {
    const SGRBarPlan *plan = self.plan;
    if (index < 0 || index >= (NSInteger)plan->tabCount) return CGRectZero;
    return CGRectInset(plan->tabFrames[index], 3, 5);
}

- (CGFloat)swellOf:(NSInteger)index {
    if (![[self tabIDAt:index] isEqualToString:_hoverID]) return 1;
    // Chroma's swell: the hovered tab grows by 14.15 pt (16 when it is the lit one) over its width.
    CGFloat width = MAX(1, CGRectGetWidth([self collapsedFrameAt:index]) + 6);
    return (width + ([self shownIndexOf:_hoverID] == (NSInteger)(_contracted ? _coLit : _exLit) ? 16 : 14.15)) / width;
}

- (void)swell:(NSInteger)index {
    SGRBarTabView *view = _tabViews[[self tabIDAt:index]];
    if (!view) return;
    CGFloat scale = [self swellOf:index];
    void (^change)(void) = ^{ view.transform = CGAffineTransformMakeScale(scale, scale); };
    if (SGRReduceMotion()) change(); else SGRAnimate(SGRMotionPress, change, nil);
}

- (CGRect)liftedFrameAt:(NSInteger)index {
    CGRect frame = [self collapsedFrameAt:index];
    return CGRectInset(frame, -4, -2);
}

- (void)lensDownAt:(NSInteger)index {
    [_sel magnify:YES];
    [_sel pressAt:[self liftedFrameAt:index] lifted:YES jump:YES];
}

- (void)lensFollow:(CGPoint)point from:(NSInteger)index {
    const SGRBarPlan *plan = self.plan;
    CGFloat lo = plan->tabCount ? CGRectGetMidX(plan->tabFrames[0]) : point.x;
    CGFloat hi = plan->tabCount ? CGRectGetMidX(plan->tabFrames[plan->tabCount - 1]) : point.x;
    [_sel followX:point.x lo:lo hi:hi];
    [self swell:index];
}

- (void)lensUpTo:(NSInteger)index {
    [_sel unliftTo:[self collapsedFrameAt:index] move:0];
    for (SGRBarTabView *view in _tabViews.allValues) {
        if (SGRReduceMotion()) view.transform = CGAffineTransformIdentity;
        else SGRAnimate(SGRMotionPress, ^{ view.transform = CGAffineTransformIdentity; }, nil);
    }
}

#pragma mark - accessibility

- (void)swiped:(UISwipeGestureRecognizer *)swipe {
    [_swipe swiped:swipe];
}

- (void)stepTab:(NSInteger)step {
    NSArray<NSString *> *tabs = [self shownTabs];
    NSInteger index = _selectedTabID ? (NSInteger)[tabs indexOfObject:_selectedTabID] : -1;
    if (index == NSNotFound) index = -1;
    index += step;
    if (index < 0 || index >= (NSInteger)tabs.count) return;
    [_soft impactOccurred];
    [self pick:tabs[(NSUInteger)index]];
}

- (void)syncShader {
    if (!SGRBarShaderAllowed()) {
        [_shader setShows:NO];
        return;
    }
    if (!_shader) {
        _shader = [SGRBarShader shaderWithSource:(id<SGRBarShaderSource>)self identifier:@"bar"];
        __weak typeof(self) weakSelf = self;
        _shader.becameReady = ^{ [weakSelf setNeedsLayout]; };
    }
    [_shader setShows:YES];
    [_shader update];
}

// The layers go around what the bar draws: the shader behind the glass, in it under the tabs, and
// over everything at the front. The shader only sizes its views; the bar places them.
- (void)placeShader {
    if (!_shader) return;
    [_shader placeInHost:self barTop:[self topEdgeIn:self]];
    [self insertSubview:_shader.behindView atIndex:0];
    [self insertSubview:_shader.glassView belowSubview:_tabRow];
    [self bringSubviewToFront:_shader.frontView];
}

- (void)updateShader {
    [_shader update];
}

// Declared by the shader's source protocol (forward-declared in the Visualizer's BarShader.h), not
// in Bar.h, which cannot see the shader's structs.
- (void)barShaderFill:(SGRBarPiece *)pieces count:(NSInteger)count moment:(SGRBarMoment *)moment in:(id)context {
    NSInteger written = 0;
    for (NSUInteger i = 0; i < _planEx.islandCount && written < count; i++) {
        if (pieces) pieces[written] = (SGRBarPiece){_planEx.islandFrames[i], MIN(20, CGRectGetHeight(_planEx.islandFrames[i]) / 2), 1, 1};
        written++;
    }
    for (NSUInteger i = 0; i < _planEx.tabCount && written < count; i++) {
        if (pieces) pieces[written] = (SGRBarPiece){_planEx.tabFrames[i], 10, 1, (NSInteger)i == _exLit};
        written++;
    }
    if (!moment) return;
    moment->contracted = _contracted ? 1 : 0;
    moment->shown = 1;
    moment->tabCount = _planEx.tabCount;
    moment->islandCount = _planEx.islandCount;
    moment->hasTrack = _hasTrack;
    moment->litTab = _exLit;
}

- (void)syncAccessibility {
    for (NSUInteger i = 0; i < _exTabs.count; i++) {
        SGRBarTabView *view = _tabViews[_exTabs[i]];
        view.accessibilityLabel = _content[_exTabs[i]].title ?: _exTabs[i];
        BOOL lit = (NSInteger)i == _exLit;
        view.accessibilityTraits = UIAccessibilityTraitButton | (lit ? UIAccessibilityTraitSelected : 0);
    }
}

#pragma mark - gesture delegate

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return ![touch.view isDescendantOfView:_sel.lens];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return YES;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (CGRectGetHeight(self.frame) > 0 && ![self pointInside:point withEvent:event]) return nil;
    // The bar takes every touch in its row, so a tap on the glass between tabs still lands.
    return self;
}

@end
