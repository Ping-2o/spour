// What a podcast page does with its keys (Podcast.h): the parts of a show or episode page it drops, the
// tabs it keeps, the header's controls, and the episode rows. The hooks that call in are PodcastPages.x.
//
// Spotify's podcast pages are SPTHubViewController hubs, the same class the artist and show pages use,
// so nothing is touched before SGRPodcastPageKindOf says the page is a show or an episode. The pages
// are built from Spotify's own components and this part has no recorded view tree for them: the hiding
// below finds a heading by its English text and hides the row it is in, and every one of those
// assumptions is called out in 36-podcast-port.md and wants a device to confirm.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Podcast.h"
#import "PodcastParts.h"

// SPTHubViewController's own URI accessors (classes928.json: spt_pageURI, viewURI).
@protocol SGPodcastPageURI <NSObject>
- (NSString *)spt_pageURI;
- (NSString *)viewURI;
@end

#pragma mark - the page

static char kPodcastPageKey, kPodcastTabWatchKey, kPodcastOverlayKey, kPodcastGlassKey,
            kPodcastPicturesKey, kPodcastDimKey, kPodcastSortAnchorKey, kPodcastSortAskKey;

static UIView *SGRPodcastPageViewOf(UIView *view);
static void SGRPodcastEachView(UIView *root, void (^visit)(UIView *view));
static NSArray<UILabel *> *SGRPodcastLabels(UIView *root);

static NSString *SGRPodcastURIOf(UIViewController *page) {
    if ([page respondsToSelector:@selector(spt_pageURI)]) return [(id<SGPodcastPageURI>)page spt_pageURI];
    if ([page respondsToSelector:@selector(viewURI)]) return [(id<SGPodcastPageURI>)page viewURI];
    return nil;
}

SGRPodcastPageKind SGRPodcastPageKindOf(UIViewController *page) {
    NSString *uri = SGRPodcastURIOf(page).lowercaseString;
    if (!uri.length) return SGRPodcastPageNone;
    if ([uri containsString:@":show:"]) return SGRPodcastPageShow;
    if ([uri containsString:@":episode:"]) return SGRPodcastPageEpisode;
    return SGRPodcastPageNone;
}

BOOL SGRPodcastPagesOn(void) {
    return SGEnabled(SGRKeyPodcastPages);
}

// The episode player's three switches. The player itself is Redesigned/Player, another part; these are
// the readers it can call without knowing this part's keys.
BOOL SGRPodcastPlayerToolsBeside(void) {
    return SGFlag(SGRKeyPodcastPlayerToolsBeside, NO);
}

BOOL SGRPodcastPlayerChapterBar(void) {
    return SGFlag(SGRKeyPodcastPlayerChapterBar, YES);
}

BOOL SGRPodcastPlayerTranscript(void) {
    return SGFlag(SGRKeyPodcastPlayerTranscript, YES);
}

// The speed watcher is the Player's own observer protocol, so it hears the player without a second
// hook on it. It is held here for the app's life (the observers are held weakly); the first podcast
// page registers it.
static void SGRPodcastWatchSpeed(void) {
    static SGRPodcastSpeedWatcher *watcher;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        watcher = [SGRPodcastSpeedWatcher new];
        SGAddPlayerStateObserver(watcher);
    });
}

// The transcript and chapter contents, made once and kept up from the transcript notification. The
// Player installs their views; making them here is what gives it one content per kind rather than one
// per stage.
SGRPodcastStageContent *SGRPodcastTranscriptContent(void) {
    static SGRPodcastStageContent *transcript;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        transcript = [[SGRPodcastStageContent alloc] initForChapters:NO];
        [[NSNotificationCenter defaultCenter] addObserverForName:SGPodcastTranscriptDidChangeNotification
                                                          object:nil queue:NSOperationQueue.mainQueue
                                                      usingBlock:^(NSNotification *note) {
            NSDictionary *info = note.userInfo;
            NSArray *lines = info[@"lines"];
            if ([lines isKindOfClass:NSArray.class]) transcript.lines = lines;
            NSString *episode = info[@"episode"];
            if ([episode isKindOfClass:NSString.class]) transcript.episode = episode;
            NSNumber *position = info[@"position"];
            if ([position isKindOfClass:NSNumber.class]) transcript.current = [transcript indexAt:position.doubleValue];
        }];
    });
    return transcript;
}

SGRPodcastStageContent *SGRPodcastChapterContent(void) {
    static SGRPodcastStageContent *chapters;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ chapters = [[SGRPodcastStageContent alloc] initForChapters:YES]; });
    return chapters;
}

UIView *SGRPodcastTranscriptStageView(void) {
    return SGRPodcastTranscriptContent().view;
}

#pragma mark - sorting

// The word on a control, from its accessibility label or the first label under it: Spotify's own sort
// and filter buttons say what they are.
static NSString *SGRPodcastWordOf(UIView *view) {
    if (view.accessibilityLabel.length) return view.accessibilityLabel;
    __block NSString *word = nil;
    SGRPodcastEachView(view, ^(UIView *child) {
        if (word.length) return;
        if ([child isKindOfClass:UILabel.class]) word = ((UILabel *)child).text;
    });
    return word ?: @"";
}

// Marks where a page's Sort control sits and records what it asked for. The anchor takes no touches
// and only follows the control's frame, so Spotify's button keeps working underneath it.
static void SGRPodcastPlaceSort(UIView *button) {
    UIView *page = SGRPodcastPageViewOf(button);
    if (!page) return;
    SGRPodcastSortAnchor *anchor = objc_getAssociatedObject(page, &kPodcastSortAnchorKey);
    if (!anchor) {
        anchor = [SGRPodcastSortAnchor buttonWithType:UIButtonTypeCustom];
        anchor.userInteractionEnabled = NO;
        anchor.accessibilityElementsHidden = YES;
        anchor.backgroundColor = UIColor.clearColor;
        [page addSubview:anchor];
        objc_setAssociatedObject(page, &kPodcastSortAnchorKey, anchor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    anchor.frame = [button convertRect:button.bounds toView:page];

    SGRPodcastSortAsk *ask = [SGRPodcastSortAsk new];
    ask.button = button;
    ask.at = CACurrentMediaTime();
    // What the page shows picked, where a label names it: Spotify owns the actual ordering.
    NSArray<NSString *> *sorts = @[@"newest", @"oldest", @"longest", @"shortest"];
    for (UILabel *label in SGRPodcastLabels(page)) {
        NSUInteger index = [sorts indexOfObject:label.text.lowercaseString];
        if (index != NSNotFound) { ask.sort = index + 1; break; }
    }
    objc_setAssociatedObject(page, &kPodcastSortAskKey, ask, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

SGRPodcastSortAsk *SGRPodcastLastSortAsk(UIViewController *page) {
    return page ? objc_getAssociatedObject(page.viewIfLoaded, &kPodcastSortAskKey) : nil;
}

// The page whose view is `view` or one of its ancestors, marked when it was first seen.
static UIView *SGRPodcastPageViewOf(UIView *view) {
    for (UIView *v = view; v; v = v.superview) {
        if (objc_getAssociatedObject(v, &kPodcastPageKey)) return v;
    }
    return nil;
}

// The hub page `vc` is inside, or nil: an entity header is a child of the page it belongs to.
static UIViewController *SGRPodcastHubOf(UIViewController *vc) {
    for (UIViewController *page = vc; page; page = page.parentViewController) {
        if ([page isKindOfClass:NSClassFromString(@"SPTHubViewController")]) return page;
        for (UIViewController *child in page.childViewControllers) {
            if ([child isKindOfClass:NSClassFromString(@"SPTHubViewController")]) return child;
        }
    }
    return nil;
}

#pragma mark - walking Spotify's views

static void SGRPodcastEachView(UIView *root, void (^visit)(UIView *view)) {
    if (!root) return;
    visit(root);
    for (UIView *child in root.subviews) SGRPodcastEachView(child, visit);
}

static NSArray<UILabel *> *SGRPodcastLabels(UIView *root) {
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    SGRPodcastEachView(root, ^(UIView *view) {
        if ([view isKindOfClass:UILabel.class] && ((UILabel *)view).text.length) [labels addObject:(UILabel *)view];
    });
    return labels;
}

// Hides the block a heading is in: the label, then a few of its ancestors, so the heading, its rule and
// its shelf go together without taking the page. Alpha, never hidden (AGENTS.md: hidden inside
// Spotify's stacks crashes).
static void SGRPodcastHideHeading(UIView *root, NSArray<NSString *> *needles) {
    for (UILabel *label in SGRPodcastLabels(root)) {
        NSString *text = label.text.lowercaseString;
        BOOL match = NO;
        for (NSString *needle in needles) {
            if ([text containsString:needle.lowercaseString]) { match = YES; break; }
        }
        if (!match) continue;
        UIView *block = label;
        for (NSInteger i = 0; i < 3 && block.superview && block.superview != root; i++) block = block.superview;
        block.alpha = 0;
        block.userInteractionEnabled = NO;
    }
}

#pragma mark - the page's keys

static void SGRPodcastApplyHides(UIView *root) {
    if (SGHidden(SGRKeyPodcastHideBestPlace)) SGRPodcastHideHeading(root, @[@"best place to start"]);
    if (SGHidden(SGRKeyPodcastHideRatings)) SGRPodcastHideHeading(root, @[@"rating"]);
    if (SGHidden(SGRKeyPodcastHideHostPicks)) SGRPodcastHideHeading(root, @[@"host recommendation", @"host pick"]);
    if (SGHidden(SGRKeyPodcastHideMoreLike)) SGRPodcastHideHeading(root, @[@"more like this"]);
    if (SGHidden(SGRKeyPodcastHideComments)) SGRPodcastHideHeading(root, @[@"comment"]);
}

static void SGRPodcastApplyTabs(UIViewController *page) {
    SGRPodcastTabWatch *watch = objc_getAssociatedObject(page, &kPodcastTabWatchKey);
    if (!watch) {
        watch = [SGRPodcastTabWatch new];
        objc_setAssociatedObject(page, &kPodcastTabWatchKey, watch, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSMutableArray<UILabel *> *tabs = [NSMutableArray array];
    NSArray<NSString *> *names = @[@"episodes", @"about", @"more like this"];
    for (UILabel *label in SGRPodcastLabels(page.viewIfLoaded)) {
        if ([names containsObject:label.text.lowercaseString]) [tabs addObject:label];
    }
    watch.labels = tabs;
    [watch place:YES];
}

static void SGRPodcastApplyPage(UIViewController *page) {
    UIView *root = page.viewIfLoaded;
    if (!root) return;
    objc_setAssociatedObject(root, &kPodcastPageKey, page, OBJC_ASSOCIATION_ASSIGN);
    SGRPodcastApplyHides(root);
    SGRPodcastApplyTabs(page);
}

void SGRPodcastPageDidLoad(UIViewController *page) {
    if (SGRPodcastPageKindOf(page) == SGRPodcastPageNone || !SGRPodcastPagesOn()) return;
    SGRPodcastApplyPage(page);
}

void SGRPodcastPageAppeared(UIViewController *page) {
    if (SGRPodcastPageKindOf(page) == SGRPodcastPageNone || !SGRPodcastPagesOn()) return;
    SGRPodcastWatchSpeed();
    SGRPodcastApplyPage(page);
}

#pragma mark - the header

void SGRPodcastHeaderLaidOut(UIViewController *header) {
    UIViewController *hub = SGRPodcastHubOf(header);
    if (!hub || SGRPodcastPageKindOf(hub) == SGRPodcastPageNone || !SGRPodcastPagesOn()) return;
    UIView *root = header.viewIfLoaded;
    if (!root) return;

    // The cover runs to the top of the page: nothing of the header paints a surface over it.
    if (SGEnabled(SGRKeyPodcastFullCover)) root.backgroundColor = UIColor.clearColor;

    // The header's buttons take glass, one pane each, made once per control.
    if (SGEnabled(SGRKeyPodcastGlassControls)) {
        SGRPodcastEachView(root, ^(UIView *view) {
            if (![view isKindOfClass:UIControl.class]) return;
            CGSize size = view.bounds.size;
            if (MIN(size.width, size.height) < 28) return;
            if (objc_getAssociatedObject(view, &kPodcastGlassKey)) return;
            objc_setAssociatedObject(view, &kPodcastGlassKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            SGRGlassInside(view, &kPodcastGlassKey, MIN(size.width, size.height));
        });
    }
}

#pragma mark - the episode rows

// An episode row is the one whose subtree names an episode: the row cells are Spotify's own and this is
// the only handle on them without a recorded tree.
static BOOL SGRPodcastLooksLikeEpisode(UIView *cell) {
    __block BOOL episode = NO;
    SGRPodcastEachView(cell, ^(UIView *view) {
        NSString *name = NSStringFromClass(view.class);
        if ([name containsString:@"Episode"] || [name containsString:@"Podcast"]) episode = YES;
    });
    return episode;
}

static NSArray<UILabel *> *SGRPodcastSortedLabels(UIView *root) {
    return [SGRPodcastLabels(root) sortedArrayUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
        if (a.font.pointSize == b.font.pointSize) return NSOrderedSame;
        return a.font.pointSize > b.font.pointSize ? NSOrderedAscending : NSOrderedDescending;
    }];
}

void SGRPodcastCellLaidOut(UICollectionViewCell *cell) {
    UIView *page = SGRPodcastPageViewOf(cell);
    if (!page || !SGRPodcastPagesOn()) return;
    if (!SGRPodcastLooksLikeEpisode(cell)) return;

    BOOL pictures = SGEnabled(SGRKeyPodcastEpisodePictures);
    NSInteger choice = SGInt(SGRKeyPodcastDescriptionLines, 1);
    NSInteger lines = choice <= 0 ? 0 : choice + 1;
    BOOL played = SGFlag(SGRKeyPodcastPlayed, NO);

    // The picture: the row's artwork goes while the switch is off, and comes back when it is on.
    if (!pictures) {
        NSMutableArray<UIView *> *found = [NSMutableArray array];
        SGRPodcastEachView(cell, ^(UIView *view) {
            if ([view isKindOfClass:UIImageView.class] && CGRectGetWidth(view.bounds) >= 32) {
                view.alpha = 0;
                [found addObject:view];
            }
        });
        objc_setAssociatedObject(cell, &kPodcastPicturesKey, found, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else {
        for (UIView *view in objc_getAssociatedObject(cell, &kPodcastPicturesKey)) view.alpha = 1;
        objc_setAssociatedObject(cell, &kPodcastPicturesKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }

    // How far the episode has played, read off the row's own progress view when it has one.
    double progress = 0;
    for (UIView *view in cell.contentView.subviews) {
        if ([view isKindOfClass:UIProgressView.class]) progress = ((UIProgressView *)view).progress;
    }

    SGRPodcastRowOverlay *overlay = objc_getAssociatedObject(cell, &kPodcastOverlayKey);
    if (!overlay && (lines > 0 || played)) {
        overlay = [[SGRPodcastRowOverlay alloc] initWithFrame:cell.contentView.bounds];
        overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [cell.contentView addSubview:overlay];
        objc_setAssociatedObject(cell, &kPodcastOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (overlay) {
        NSArray<UILabel *> *labels = SGRPodcastSortedLabels(cell.contentView);
        UILabel *title = labels.firstObject;
        UILabel *desc = nil, *date = nil;
        for (UILabel *label in labels) {
            if (label == title) continue;
            if (label.text.length > desc.text.length) desc = label;
            BOOL shortText = label.text.length <= 24;
            BOOL dated = [label.text rangeOfCharacterFromSet:[NSCharacterSet decimalDigitCharacterSet]].location != NSNotFound;
            if (shortText && dated) date = label;
        }
        overlay.title.text = title.text;
        overlay.desc.text = desc.text;
        overlay.desc.numberOfLines = lines;
        overlay.desc.alpha = lines > 0 ? 1 : 0;
        overlay.date.text = date.text;
        CGRect next = overlay.pill.fill.frame;
        next.size.width = CGRectGetWidth(overlay.pill.frame) * MIN(MAX(progress, 0), 1);
        overlay.pill.fill.frame = next;
    }

    // A played episode fades back, the way the Music app dims one, while the switch is on.
    if (played) {
        cell.contentView.alpha = progress >= 0.95 ? 0.55 : 1;
        objc_setAssociatedObject(cell, &kPodcastDimKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (objc_getAssociatedObject(cell, &kPodcastDimKey)) {
        cell.contentView.alpha = 1;
        objc_setAssociatedObject(cell, &kPodcastDimKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

#pragma mark - the tabs

void SGRPodcastTabPressed(UIView *button) {
    UIView *page = SGRPodcastPageViewOf(button);
    if (!page) return;
    UIViewController *controller = objc_getAssociatedObject(page, &kPodcastPageKey);
    if (![controller isKindOfClass:UIViewController.class]) return;
    SGRPodcastApplyTabs((UIViewController *)controller);
    NSString *word = SGRPodcastWordOf(button).lowercaseString;
    if ([word containsString:@"sort"] || [word containsString:@"filter"]) SGRPodcastPlaceSort(button);
}
