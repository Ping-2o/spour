// Home redesign: the header the way the Music app has it. The filter pills (All, Music, Podcasts) go and
// a large title takes their place at the leading edge; the avatar that opens the side drawer moves to the
// trailing edge with a filter button beside it; the scrim Spotify lays behind the header goes too, the soft
// scroll edge (Kit/SGREdgeEffect.x) being what keeps the title clear of the page scrolling under it, as on
// every other redesigned page.
//
// Chroma's header is this shape: its preview draws "redesign.home.header.title" ("Home") and a
// "redesign.home.header.filter.button" carrying the SF Symbol "line.3.horizontal.decrease", and its
// strings name the three feed chips "home-feed-default", "home-feed-music-chip" and
// "home-feed-podcasts-chip". The filter button below opens a menu of those three and taps the pill
// Spotify already has, so the feed changes as it does from the pill itself. Its default is no filter
// hidden: spotifyglass.hide.homePills is read with a NO default (mov x2, #0 at Chroma 0x1ccf48).
//
// Both top buttons are glass: the avatar is a 40pt glass circle inside Spotify's 32x34 face container
// and the filter is a 36pt glass circle inside its own button (SGRGlassInside). Glass takes the
// appearance it inherits, so both are forced dark like every pane outside Spotify's navigation stacks.
//
// Tree (trees/clean/home/10.txt:3018-3051): FunkisViewController's view holds a 402x112 UIView around
// Reprise_LiquidGlassKit LiquidGlass.GradientView (the scrim) and, at {0, 62}, an
// ElementView<HomeHeaderElement> 402x50 holding HomeHeaderView > UIStackView {0, 8} 402x34 of two arranged
// views: ListeningActivity_ElementsKit.AdaptiveFaceContainer {16, 0} 32x34 (the avatar,
// id=Components.UI.SideDrawerButton) and LiquidGlass.LeadingFadeMaskView {48, 1} 354x32 around
// Home_PillUIKit.PillScrollView.
//
// The avatar moves by the stack's layout direction rather than by a frame of ours. Right to left, the stack
// lays its first view out at the trailing edge itself on every pass, whatever width the face container
// takes when friends listening show beside the avatar; its leading margin, 16pt, is the one Spotify gives
// the header in a right to left language. The pills stay in the stack with no alpha rather than hidden,
// the way the redesign takes any view out of a stack Spotify arranges (Kit/SGRRestyle.h).
//
// The title is Spotify's own name for the tab, read off its tab bar item (id=TabBar.Item.Home, 10.txt:3100),
// so it follows the app's language.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Home.h"

// Tries at finding the tab's name before settling for the English one: a miss walks the window.
static const NSUInteger kTitleTries = 8;

static char kTitleKey, kTabKey;
static char kAvatarGlassKey, kFilterGlassKey, kFilterButtonKey, kFilterMenuKey;
static NSString *sg_tabName;

// The three chips the filter button offers, as Chroma names them.
static NSString *const kPillAll = @"home-feed-default";
static NSString *const kPillMusic = @"home-feed-music-chip";
static NSString *const kPillPodcasts = @"home-feed-podcasts-chip";

static void vanish(UIView *view) {
    if (!view) return;
    if (view.alpha != 0) view.alpha = 0;
    view.userInteractionEnabled = NO;
    view.accessibilityElementsHidden = YES;
}

static UIView *childNamed(UIView *host, NSString *marker) {
    for (UIView *sub in host.subviews) {
        if ([NSStringFromClass(sub.class) containsString:marker]) return sub;
    }
    return nil;
}

static NSString *tabName(UIWindow *window) {
    if (sg_tabName || !window) return sg_tabName ?: @"Home";
    static NSUInteger tries;
    if (tries >= kTitleTries) return @"Home";
    tries++;
    UIView *item = SGRFindByIdentifier(window, @"TabBar.Item.Home", &kTabKey);
    __block NSString *name = nil;
    if (item) SGForEachView(item, ^(UIView *v) {
        if (!name && [v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) name = ((UILabel *)v).text;
    });
    if (!name) {
        if (tries == kTitleTries) SGLog(@"redesign home: the Home tab's name not found, the title stays English");
        return @"Home";
    }
    sg_tabName = [name copy];
    SGLog(@"redesign home: title \"%@\" from the tab bar", sg_tabName);
    return sg_tabName;
}

static UILabel *titleIn(UIView *header) {
    UILabel *title = objc_getAssociatedObject(header, &kTitleKey);
    if (!title) {
        title = [UILabel new];
        title.textColor = SGRPrimary();
        title.accessibilityTraits = UIAccessibilityTraitHeader;
        title.adjustsFontSizeToFitWidth = YES;
        title.minimumScaleFactor = 0.6;
        title.userInteractionEnabled = NO;
        objc_setAssociatedObject(header, &kTitleKey, title, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (title.superview != header) [header addSubview:title];
    return title;
}

// The header's views, found once: the page lays out again as it appears, and the walk names classes.
static __weak UIView *sg_header;
static __weak UIStackView *sg_stack;
static __weak UIView *sg_scrim;

static BOOL findHeader(UIView *view) {
    if (sg_stack && [sg_stack isDescendantOfView:view]) return YES;
    for (UIView *wrapper in view.subviews) {
        UIView *scrim = childNamed(wrapper, @"GradientView");
        if (scrim) sg_scrim = scrim;
    }
    UIView *header = childNamed(childNamed(view, @"HomeHeaderElement"), @"HomeHeaderView");
    for (UIView *sub in header.subviews) {
        if ([sub isKindOfClass:UIStackView.class]) sg_stack = (UIStackView *)sub;
    }
    sg_header = header;
    if (sg_stack) return YES;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ SGLog(@"redesign home: header stack not found, header left as Spotify's"); });
    return NO;
}

// The pill Spotify keeps for a kind: its identifier first, its label as a fallback.
static UIControl *pillIn(UIView *header, NSString *identifier, NSString *title) {
    __block UIControl *named = nil, *titled = nil;
    SGForEachView(header, ^(UIView *v) {
        if (![v isKindOfClass:UIControl.class]) return;
        if ([v.accessibilityIdentifier isEqualToString:identifier]) named = (UIControl *)v;
        if (!titled) {
            __block NSString *text = nil;
            SGForEachView(v, ^(UIView *inner) {
                if (!text && [inner isKindOfClass:UILabel.class]) text = ((UILabel *)inner).text;
            });
            if ([text isEqualToString:title]) titled = (UIControl *)v;
        }
    });
    return named ?: titled;
}

static BOOL pillSelected(UIView *header, NSString *identifier) {
    UIControl *pill = pillIn(header, identifier, nil);
    return pill.isSelected;
}

static void tapPill(UIView *header, NSString *identifier, NSString *title) {
    UIControl *pill = pillIn(header, identifier, title);
    if (!pill) return;
    [pill sendActionsForControlEvents:UIControlEventTouchUpInside];
    SGLog(@"redesign home: filter tapped %@", title);
}

// The filter button's menu, rebuilt only when which pill is selected changes: a menu assigned on every
// layout pass would close while it is open.
static void updateMenu(UIView *header, UIButton *button) {
    NSUInteger selected = 0;
    if (pillSelected(header, kPillMusic)) selected = 1;
    else if (pillSelected(header, kPillPodcasts)) selected = 2;
    NSNumber *signature = @(selected);
    if ([objc_getAssociatedObject(button, &kFilterMenuKey) isEqual:signature]) return;
    objc_setAssociatedObject(button, &kFilterMenuKey, signature, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSArray<NSString *> *titles = @[@"All", @"Music", @"Podcasts"];
    NSArray<NSString *> *ids = @[kPillAll, kPillMusic, kPillPodcasts];
    NSMutableArray<UIAction *> *actions = [NSMutableArray array];
    __weak UIView *weakHeader = header;
    for (NSUInteger i = 0; i < titles.count; i++) {
        UIAction *action = [UIAction actionWithTitle:titles[i] image:nil identifier:nil handler:^(UIAction *chosen) {
            UIView *strongHeader = weakHeader;
            if (strongHeader) tapPill(strongHeader, ids[i], titles[i]);
        }];
        action.state = i == selected ? UIMenuElementStateOn : UIMenuElementStateOff;
        [actions addObject:action];
    }
    button.menu = [UIMenu menuWithTitle:@"" children:actions];
}

static UIButton *filterButtonIn(UIView *header) {
    UIButton *button = objc_getAssociatedObject(header, &kFilterButtonKey);
    if (button) return button;
    button = [UIButton buttonWithType:UIButtonTypeSystem];
    button.accessibilityIdentifier = @"redesign.home.header.filter.button";
    button.accessibilityLabel = @"Filter";
    [button setImage:[UIImage systemImageNamed:@"line.3.horizontal.decrease"] forState:UIControlStateNormal];
    button.tintColor = SGRPrimary();
    button.showsMenuAsPrimaryAction = YES;
    button.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    objc_setAssociatedObject(header, &kFilterButtonKey, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [header addSubview:button];
    return button;
}

static void layoutHeader(UIViewController *page) {
    UIView *view = page.viewIfLoaded;
    if (!view || !findHeader(view)) return;
    UIView *header = sg_header;
    UIStackView *stack = sg_stack;
    vanish(sg_scrim);

    static Class faceClass;
    if (!faceClass) faceClass = NSClassFromString(@"_TtC29ListeningActivity_ElementsKit21AdaptiveFaceContainer");
    UIView *face = nil;
    for (UIView *part in stack.arrangedSubviews) {
        if (faceClass && [part isKindOfClass:faceClass]) face = part;
        else vanish(part);
    }
    if (stack.semanticContentAttribute != UISemanticContentAttributeForceRightToLeft) {
        stack.semanticContentAttribute = UISemanticContentAttributeForceRightToLeft;
        [stack setNeedsLayout];
    }
    [stack layoutIfNeeded];

    // The avatar is a glass circle inside Spotify's face container, which keeps its own avatar and
    // touch; the circle is the control layer under it and follows it wherever the stack puts it.
    if (face) SGRGlassInside(face, &kAvatarGlassKey, 40);

    // The filter button sits just before the avatar, with the menu of the three feed kinds, and the
    // title ends before it rather than under it.
    UIButton *filter = filterButtonIn(header);
    updateMenu(header, filter);
    CGFloat filterSide = 36, gap = SGRGrid;
    CGRect faceFrame = face ? [stack convertRect:face.frame toView:header] : CGRectNull;
    CGFloat filterX = CGRectIsNull(faceFrame) ? header.bounds.size.width - SGRSideMargin - filterSide : CGRectGetMinX(faceFrame) - gap - filterSide;
    CGRect filterFrame = CGRectMake(round(filterX), round(CGRectGetMidY(stack.frame) - filterSide / 2), filterSide, filterSide);
    if (!CGRectEqualToRect(filter.frame, filterFrame)) filter.frame = filterFrame;
    SGRGlassInside(filter, &kFilterGlassKey, filterSide);

    UILabel *title = titleIn(header);
    NSString *text = tabName(header.window);
    if (![title.text isEqualToString:text]) {
        title.text = text;
        title.accessibilityLabel = text;
    }
    UIFont *font = SGRFont(UIFontTextStyleLargeTitle, UIFontWeightBold, UIContentSizeCategoryLarge);
    if (![title.font isEqual:font]) title.font = font;

    CGFloat trailing = filterX - SGRGrid;
    CGFloat height = ceil(font.lineHeight);
    CGRect frame = CGRectMake(SGRSideMargin, round(CGRectGetMidY(stack.frame) - height / 2), MAX(0, trailing - SGRSideMargin), height);
    if (!CGRectEqualToRect(title.frame, frame)) title.frame = frame;

    // The first pass that laid the header out, not the first pass at all: a page appearing lays out
    // before its views have a size, and the avatar joins the stack a pass later, so a line off that
    // pass would record a header 0x0 with no avatar in it (62-device-log.md §3). Search and Library
    // gate their own line the same way.
    static BOOL logged;
    if (!logged && header.window && header.bounds.size.width > 0 && face) {
        logged = YES;
        SGLog(@"redesign home: header %@, avatar %@ in the stack %@, title %@, scrim %@", NSStringFromCGRect(header.frame),
              NSStringFromCGRect(face.frame), NSStringFromCGRect(stack.frame), NSStringFromCGRect(frame),
              sg_scrim ? @"found" : @"not found");
    }
}

%hook _TtC19Home_FunkisPageImpl20FunkisViewController
- (void)viewDidLayoutSubviews {
    %orig;
    CFTimeInterval began = SGRHomeProbeBegin();
    layoutHeader((UIViewController *)self);
    SGRHomeProbeEnd(SGRHomeProbeHeader, began);
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    %orig;
    [((UIViewController *)self).viewIfLoaded setNeedsLayout];
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[
        @"_TtC19Home_FunkisPageImpl20FunkisViewController",
        @"_TtC29ListeningActivity_ElementsKit21AdaptiveFaceContainer",
    ]);
}
