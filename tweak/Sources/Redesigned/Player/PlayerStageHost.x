// Player redesign: the stage over the player's cover. A thumbnail in the cover band opens the wide
// stage (the lyrics) and, held, the mixer; the player's own lyrics screen is left alone, so the two
// never show at once.
//
// The host is the view the cover list sits in, found the way PlayerArtwork.x finds the cover: the
// player lays out _TtC35NowPlaying_ContentLayerPlatformImpl24AccessibleCollectionView, and the
// overlay goes beside it, above it, taking no touch but its own.
//
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Player.h"
#import "PlayerMixer.h"
#import "PlayerStage.h"
#import "PlayerDisc.h"
#import "PlayerLandscape.h"
#import "Shared/Player/PlayerState.h"

static char kOverlayKey, kStageKey, kMixerKey, kStageWatcherKey, kHoldKey;

static void showStage(SGRPlayerStageOverlay *overlay);

#pragma mark - the stage watcher

// Tells the stage content what the player is doing: the mixer's meters go dark while it is paused.
@interface SGRPlayerStageWatcher : NSObject <SGPlayerStateObserver>
@property (nonatomic, weak) SGRPlayerMixerContent *mixer;
@end

@implementation SGRPlayerStageWatcher {
    BOOL _paused;
}

- (instancetype)init {
    self = [super init];
    if (self) SGAddPlayerStateObserver(self);
    return self;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    BOOL paused = state.isPaused;
    if (paused == _paused) return;
    _paused = paused;
    [self.mixer setPaused:paused];
}
@end

#pragma mark - the swipe down

// Pulling the stage down puts it away: it follows the finger and, past a quarter of its height or a
// flick, collapses; short of that it springs back.
@interface SGRPlayerSwipeDown : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic) BOOL fired;
@property (nonatomic, copy) void (^onCollapse)(void);
+ (instancetype)shared;
- (void)collapse:(UIView *)view distance:(CGFloat)distance speed:(CGFloat)speed;
- (void)panned:(UIPanGestureRecognizer *)pan;
@end

@implementation SGRPlayerSwipeDown

+ (instancetype)shared {
    static SGRPlayerSwipeDown *swipe;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ swipe = [SGRPlayerSwipeDown new]; });
    return swipe;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (![gesture isKindOfClass:UIPanGestureRecognizer.class] || !gesture.view) return NO;
    CGPoint speed = [(UIPanGestureRecognizer *)gesture velocityInView:gesture.view];
    return speed.y > 0 && fabs(speed.y) > fabs(speed.x);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    // A lyrics scroll may run under the pull; a fader's pan may not.
    return [other.view isKindOfClass:UIScrollView.class];
}

- (void)collapse:(UIView *)view distance:(CGFloat)distance speed:(CGFloat)speed {
    if (!view) return;
    CGFloat height = MAX(1, CGRectGetHeight(view.bounds));
    CGFloat pulled = MAX(0, distance);
    CGFloat t = MIN(1, pulled / height);
    view.transform = CGAffineTransformMakeTranslation(0, pulled);
    view.alpha = 1 - 0.6 * t;
    _fired = pulled > height * 0.25 || speed > 900;
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    UIView *view = pan.view;
    CGPoint move = [pan translationInView:view];
    CGPoint speed = [pan velocityInView:view];
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            _fired = NO;
            break;
        case UIGestureRecognizerStateChanged:
            [self collapse:view distance:MAX(0, move.y) speed:0];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
            [self collapse:view distance:MAX(0, move.y) speed:speed.y];
            if (_fired) {
                if (self.onCollapse) self.onCollapse();
            } else {
                [UIView animateWithDuration:0.25 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
                    view.transform = CGAffineTransformIdentity;
                    view.alpha = 1;
                } completion:nil];
            }
            break;
        default:
            break;
    }
}

@end

static SGRPlayerWideStage *stageIn(SGRPlayerStageOverlay *overlay, BOOL create) {
    SGRPlayerWideStage *wide = objc_getAssociatedObject(overlay, &kStageKey);
    if (wide || !create) return wide;
    wide = [[SGRPlayerWideStage alloc] initWithFrame:overlay.bounds];
    wide.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    wide.backgroundColor = [UIColor colorWithWhite:0 alpha:0.82];
    wide.hidden = YES;
    [overlay insertSubview:wide belowSubview:overlay.thumb];
    overlay.stage = wide;
    objc_setAssociatedObject(overlay, &kStageKey, wide, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    SGRPlayerSwipeDown *swipe = [SGRPlayerSwipeDown shared];
    __weak SGRPlayerStageOverlay *weakOverlay = overlay;
    swipe.onCollapse = ^{
        SGRPlayerStageOverlay *strongOverlay = weakOverlay;
        if (!strongOverlay || strongOverlay.stage.hidden) return;
        showStage(strongOverlay);
    };
    UIPanGestureRecognizer *pull = [[UIPanGestureRecognizer alloc] initWithTarget:swipe action:@selector(panned:)];
    pull.delegate = swipe;
    [wide addGestureRecognizer:pull];

    SGRLandscapeScrubber *scrubber = [[SGRLandscapeScrubber alloc] initWithFrame:CGRectZero];
    scrubber.tag = 710;
    scrubber.onSeek = ^(double position) {
        id<SPTPlayer> player = SGPlayer();
        if (player) [player seekTo:position];
    };
    [wide addSubview:scrubber];
    return wide;
}

static SGRPlayerMixerContent *mixerIn(SGRPlayerWideStage *wide, BOOL create) {
    SGRPlayerMixerContent *mixer = objc_getAssociatedObject(wide, &kMixerKey);
    if (mixer || !create) return mixer;
    mixer = [SGRPlayerMixerContent new];
    UIView *view = mixer.view;
    view.frame = wide.bounds;
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    view.hidden = YES;
    [wide addSubview:view];
    objc_setAssociatedObject(wide, &kMixerKey, mixer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    SGRPlayerStageWatcher *watcher = objc_getAssociatedObject(mixer, &kStageWatcherKey);
    if (!watcher) {
        watcher = [SGRPlayerStageWatcher new];
        watcher.mixer = mixer;
        objc_setAssociatedObject(mixer, &kStageWatcherKey, watcher, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return mixer;
}

static void showStage(SGRPlayerStageOverlay *overlay) {
    SGRPlayerWideStage *wide = stageIn(overlay, YES);
    wide.hidden = !wide.hidden;
    overlay.cover.hidden = !wide.hidden;
    if (!wide.hidden) [overlay bringSubviewToFront:overlay.thumb];
    else {
        mixerIn(wide, NO).view.hidden = YES;
        wide.box.hidden = NO;
    }
}

static void showMixer(SGRPlayerStageOverlay *overlay) {
    SGRPlayerWideStage *wide = stageIn(overlay, YES);
    if (wide.hidden) showStage(overlay);
    SGRPlayerMixerContent *mixer = mixerIn(wide, YES);
    BOOL show = mixer.view.hidden;
    mixer.view.hidden = !show;
    wide.box.hidden = show;
    [mixer setBand:UIEdgeInsetsMake(wide.safeAreaInsets.top, 0, wide.safeAreaInsets.bottom, 0) duration:0];
    if (show) [overlay bringSubviewToFront:overlay.thumb];
}

static void place(SGRPlayerStageOverlay *overlay, UIView *host) {
    CGRect band = SGRPlayerArtworkAreaIn(host);
    if (CGRectIsNull(band) || CGRectIsEmpty(band)) {
        overlay.hidden = YES;
        return;
    }
    overlay.hidden = NO;
    overlay.frame = band;
    if (!overlay.stage.hidden) [(SGRPlayerWideStage *)overlay.stage setNeedsLayout];
    SGRLandscapeScrubber *scrubber = (SGRLandscapeScrubber *)[overlay.stage viewWithTag:710];
    if (scrubber) {
        CGRect bounds = overlay.stage.bounds;
        scrubber.frame = CGRectMake(SGRSideMargin, CGRectGetHeight(bounds) - 28, MAX(0, CGRectGetWidth(bounds) - 2 * SGRSideMargin), 24);
        SPTPlayerState *state = SGPlayerState();
        if (state) {
            scrubber.track = state.duration;
            scrubber.position = state.position;
        }
    }
    [host bringSubviewToFront:overlay];
}

// The hold on the thumbnail, a target of its own rather than a category on the overlay: one class,
// one @implementation.
@interface SGRStageHoldTarget : NSObject
@property (nonatomic, weak) SGRPlayerStageOverlay *overlay;
- (void)held:(UILongPressGestureRecognizer *)hold;
@end

@implementation SGRStageHoldTarget
- (void)held:(UILongPressGestureRecognizer *)hold {
    if (hold.state != UIGestureRecognizerStateBegan) return;
    SGRPlayerStageOverlay *overlay = self.overlay;
    if (overlay) showMixer(overlay);
}
@end

static void hostIn(UIView *list) {
    UIView *host = list.superview;
    if (!host) return;
    SGRPlayerStageOverlay *overlay = objc_getAssociatedObject(host, &kOverlayKey);
    if (!SGEnabled(SGRKeyStageThumb) || SGRPlayerLyricsOpen()) {
        overlay.hidden = YES;
        return;
    }
    if (!overlay) {
        overlay = [[SGRPlayerStageOverlay alloc] initWithFrame:host.bounds];
        overlay.cover.contentMode = UIViewContentModeScaleAspectFill;
        overlay.thumb.face.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.4];
        SGRDiscAttachTo(overlay.thumb);
        __weak SGRPlayerStageOverlay *weakOverlay = overlay;
        overlay.thumb.onTap = ^{ if (weakOverlay) showStage(weakOverlay); };
        SGRStageHoldTarget *holdTarget = [SGRStageHoldTarget new];
        holdTarget.overlay = overlay;
        UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:holdTarget action:@selector(held:)];
        hold.minimumPressDuration = 0.45;
        [overlay.thumb addGestureRecognizer:hold];
        objc_setAssociatedObject(overlay, &kHoldKey, holdTarget, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(host, &kOverlayKey, overlay, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [host addSubview:overlay];
    }
    place(overlay, host);
}

%hook _TtC35NowPlaying_ContentLayerPlatformImpl24AccessibleCollectionView
- (void)layoutSubviews {
    %orig;
    hostIn((UIView *)self);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC35NowPlaying_ContentLayerPlatformImpl24AccessibleCollectionView"]);
}
