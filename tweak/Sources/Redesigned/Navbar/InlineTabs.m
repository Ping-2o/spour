// The redesign's tab bar as a controller: see InlineTabs.h. Ported from Chroma's SGRInlineTabs,
// SGRInlineHost and SGRInlinePage. Not installed on the live bar yet: the bar it hosts is the core
// in Bar.h, without the islands, capsule mini player or shaders, so TabBar.x keeps the system bar
// until those land and this can be tried on a device.
#import "Core/SGCore.h"
#import "InlineTabs.h"
#import "Bar.h"
#import "Navbar.h"
#import "Redesigned/Kit/SGRTokens.h"
#import "Settings/SGPage.h"
#import "Shared/Navigation/Links.h"

#pragma mark - SGRInlineHost

@implementation SGRInlineHost

- (void)setTabs:(UITabBarController *)tabs {
    [_tabs.view removeFromSuperview];
    _tabs = tabs;
    if (tabs) [self addSubview:tabs.view];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _tabs.view.frame = self.bounds;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self) return _tabs.view;
    return hit;
}

@end

#pragma mark - SGRInlinePage

@implementation SGRInlinePage

- (void)loadView {
    self.view = [SGRInlineHost new];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _profileButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_profileButton setImage:[UIImage systemImageNamed:@"person.crop.circle"] forState:UIControlStateNormal];
    [_profileButton addTarget:self action:@selector(profileTapped) forControlEvents:UIControlEventTouchUpInside];
    SGRInlineTabs *tabs = [SGRInlineTabs new];
    ((SGRInlineHost *)self.view).tabs = tabs;
    [self addChildViewController:tabs];
    [tabs didMoveToParentViewController:self];
    [self syncProfileItem];
}

- (void)profileTapped {
    NSURL *url = [NSURL URLWithString:@"spotify:profile"];
    if (!SGOpenSpotifyURI(url)) SGLog(@"navbar: no profile handler for %@", url);
}

- (void)syncProfileItem {
    if (!_profileButton) return;
    if (@available(iOS 26.0, *)) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:_profileButton];
    } else {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"person.crop.circle"] style:UIBarButtonItemStylePlain target:self action:@selector(profileTapped)];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self syncProfileItem];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _profileButton.frame = CGRectMake(0, 0, 32, 32);
}

@end

#pragma mark - SGRInlineTabs

@interface SGRInlineTabs () <UITabBarControllerDelegate, UIGestureRecognizerDelegate, SGRCustomBarDelegate>
@end

@implementation SGRInlineTabs {
    BOOL _separate;
    BOOL _holding;
    BOOL _hasTrack;
    BOOL _touchedLead;
    BOOL _leadRedirected;
    BOOL _glyphRetryQueued;
    __weak UIView *_stockBar;
    NSArray<UIView *> *_sources;
    id _accessory;
    SGRCustomBar *_custom;
    NSUInteger _glyphRetries;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    self.delegate = self;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.clearColor;
}

- (SGRCustomBar *)custom {
    if (_custom) return _custom;
    _custom = [[SGRCustomBar alloc] initWithFrame:CGRectZero];
    _custom.delegate = self;
    [self.view addSubview:_custom];
    return _custom;
}

- (BOOL)isMinimized {
    return _custom.isContracted;
}

- (void)setMinimized:(BOOL)minimized {
    [_custom setContracted:minimized animated:YES];
}

- (void)minimizedChanged {
    [_custom setContracted:!_custom.isContracted animated:YES];
}

- (BOOL)isMiddle:(NSUInteger)index {
    return _sources.count && index == _sources.count / 2;
}

- (void)leadingTapped:(id)sender {
    _touchedLead = YES;
    if (_sources.count) self.selectedIndex = 0;
}

- (void)playerStateDidChange:(id)state {
    self.hasTrack = YES;
}

- (void)pickAccessory {
    // UITabAccessory is iOS 26's; the capsule mini player is another slice.
    SGLog(@"navbar: accessory pick (the mini player is another slice)");
}

- (void)refitAccessory {
}

#pragma mark properties

- (UIView *)stockBar { return _stockBar; }

- (void)setStockBar:(UIView *)stockBar {
    _stockBar = stockBar;
    NSMutableArray *sources = [NSMutableArray array];
    for (UIView *item in SGRowIn(stockBar).arrangedSubviews) if (!item.hidden) [sources addObject:item];
    self.sources = sources;
}

- (NSArray<UIView *> *)sources { return _sources; }

- (void)setSources:(NSArray<UIView *> *)sources {
    _sources = [sources copy] ?: @[];
    NSMutableArray<SGRBarTabContent *> *tabs = [NSMutableArray array];
    for (UIView *source in _sources) {
        NSString *title = nil;
        for (UIView *v in source.subviews) if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) { title = ((UILabel *)v).text; break; }
        SGRBarTabContent *content = [SGRBarTabContent new];
        content.tabID = title ?: NSStringFromClass(source.class);
        content.title = title ?: @"Tab";
        content.tapAction = SGRBarActionTab;
        [tabs addObject:content];
    }
    if (tabs.count) [self.custom setTabs:tabs];
}

- (BOOL)separate { return _separate; }
- (void)setSeparate:(BOOL)separate { _separate = separate; [self.view setNeedsLayout]; }
- (id)accessory { return _accessory; }
- (void)setAccessory:(id)accessory { _accessory = accessory; }
- (BOOL)holding { return _holding; }
- (void)setHolding:(BOOL)holding { _holding = holding; }
- (BOOL)hasTrack { return _hasTrack; }
- (void)setHasTrack:(BOOL)hasTrack { _hasTrack = hasTrack; [self.custom setHasTrack:hasTrack animated:YES]; }
- (void)setCustom:(SGRCustomBar *)custom { _custom = custom; }
- (BOOL)touchedLead { return _touchedLead; }
- (void)setTouchedLead:(BOOL)touchedLead { _touchedLead = touchedLead; }
- (BOOL)leadRedirected { return _leadRedirected; }
- (void)setLeadRedirected:(BOOL)leadRedirected { _leadRedirected = leadRedirected; }
- (NSUInteger)glyphRetries { return _glyphRetries; }
- (void)setGlyphRetries:(NSUInteger)glyphRetries { _glyphRetries = glyphRetries; }
- (BOOL)glyphRetryQueued { return _glyphRetryQueued; }
- (void)setGlyphRetryQueued:(BOOL)glyphRetryQueued { _glyphRetryQueued = glyphRetryQueued; }

#pragma mark delegate

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunguarded-availability-new"
// UITab is iOS 18's; on an older OS UIKit never sends these, the old delegate methods do.
- (BOOL)tabBarController:(UITabBarController *)controller shouldSelectTab:(UITab *)tab {
    return !_holding;
}

- (void)tabBarController:(UITabBarController *)controller didSelectTab:(UITab *)selectedTab previousTab:(UITab *)previousTab {
    [_custom setSelectedTabID:[_custom shownTabs].count ? [_custom shownTabs][MIN((NSUInteger)controller.selectedIndex, [_custom shownTabs].count - 1)] : nil animated:YES];
}

#pragma clang diagnostic pop

- (void)holdOnFloatingBar:(UIGestureRecognizer *)hold {
    if (hold.state == UIGestureRecognizerStateBegan) SGOpenModSettings(self.view);
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer { return YES; }

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldReceiveTouch:(UITouch *)touch {
    return ![touch.view isKindOfClass:UIControl.class];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

- (id)settingsSource {
    return self.selectedViewController ?: self;
}

- (void)customBar:(SGRCustomBar *)bar didPickTab:(NSString *)tabID again:(BOOL)again {
    NSInteger index = -1;
    for (NSUInteger i = 0; i < _sources.count; i++) {
        NSString *title = _sources[i].accessibilityLabel;
        if ([title isEqualToString:tabID]) { index = (NSInteger)i; break; }
    }
    if (index >= 0) {
        self.selectedIndex = (NSUInteger)index;
        return;
    }
    NSURL *url = SGRNavbarTabURL(tabID);
    if (url && !SGOpenSpotifyURI(url)) SGLog(@"navbar: cannot open tab %@", tabID);
}

- (id)customBarActionSource:(SGRCustomBar *)bar {
    return [self settingsSource];
}

- (void)held:(UIGestureRecognizer *)hold {
    if (hold.state == UIGestureRecognizerStateBegan) SGOpenModSettings(self.view);
}

@end
