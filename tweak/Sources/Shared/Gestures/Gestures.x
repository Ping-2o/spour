// A double tap on the player, read against the grid Settings draws: the recognizer, what each cell does
// and the player controls it does it with. Which view of the player it goes on is each look's own
// hookup (Native/Player/PlayerGestures.x, Redesigned/Player/PlayerGestures.x), which call SGGestureAttach.
//
// The player already answers a sideways swipe with the next track and a vertical drag with the
// cards below, which leaves the double tap as the one gesture free to take.
#import "Core/SGCore.h"
#import "Gestures.h"
#import "Headers/SPTNowPlayingPlaybackController.h"

static __weak _TtC23NowPlaying_PlatformImpl28StatefulPlayerImplementation *sg_player;
static void (^sg_observer)(SGGestureAction action);

void SGGestureSetObserver(void (^observer)(SGGestureAction action)) {
    sg_observer = [observer copy];
}

#pragma mark - what a cell does

static void perform(SGGestureAction action) {
    _TtC23NowPlaying_PlatformImpl28StatefulPlayerImplementation *player = sg_player;
    if (!player) return;
    if (action != SGGestureNothing && sg_observer) sg_observer(action);
    SPTPlayerRestrictions *restrictions = player.restrictions;
    switch (action) {
        case SGGestureNothing:
            break;
        case SGGestureSeekBack:
            if (!restrictions.disallowSeeking) [player seekRelativeToCurrentPositionBy:-SGGestureStep()];
            break;
        case SGGestureSeekForward:
            if (!restrictions.disallowSeeking) [player seekRelativeToCurrentPositionBy:SGGestureStep()];
            break;
        case SGGesturePlayPause:
            if (player.isPaused ? !restrictions.disallowResuming : !restrictions.disallowPausing) {
                [player setIsPaused:!player.isPaused];
            }
            break;
        case SGGestureNextTrack:
            if (!restrictions.disallowSkippingToNextTrack) [player skipToNextTrackTimes:1 whileDragging:NO];
            break;
        case SGGesturePreviousTrack:
            if (!restrictions.disallowSkippingToPreviousTrack) [player skipToPreviousTrackTimes:1 whileDragging:NO];
            break;
        case SGGestureShuffle:
            if (!restrictions.disallowTogglingShuffle) [player setIsShufflingContext:!player.isShufflingContext];
            break;
        case SGGestureRepeat: {
            SPTPlayerOptions *options = [[player.playerState options] copy];
            if (options.repeatingTrack) {
                options.repeatingTrack = NO;
                options.repeatingContext = NO;
            } else if (options.repeatingContext) {
                options.repeatingTrack = YES;
            } else {
                options.repeatingContext = YES;
            }
            [player setOptions:options];
            break;
        }
    }
}

#pragma mark - the recognizer

@interface SGGestureTarget : NSObject
@end

@implementation SGGestureTarget

- (void)doubleTapped:(UITapGestureRecognizer *)tap {
    // The recognizer outlives the switch: it stays on the player once attached, so the switch is
    // read here as well and the gesture stops the moment it goes off.
    if (!SGFlag(SGKeyGestures, NO)) return;
    // The host is the queue scrolled sideways, so a tap lands in content coordinates a few million
    // points out; its bounds origin is that scroll, and taking it off gives the point on screen.
    UIView *host = tap.view;
    CGRect visible = host.bounds;
    CGPoint point = [tap locationInView:host];
    point.x -= visible.origin.x;
    point.y -= visible.origin.y;
    NSInteger cell = SGGestureCellAt(point, visible.size);
    NSArray<NSNumber *> *zones = SGGestureZones();
    if (cell < 0 || cell >= (NSInteger)zones.count) return;
    perform((SGGestureAction)zones[(NSUInteger)cell].integerValue);
}

@end

static SGGestureTarget *target(void) {
    static SGGestureTarget *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGGestureTarget new]; });
    return shared;
}

// Spotify's own single tap on the player scrolls it to the cards below, and would fire on the first
// of a pair as well; every one above the artwork is asked to wait for the double tap to miss.
static void yieldSingleTaps(UIView *host, UITapGestureRecognizer *tap) {
    for (UIView *view = host; view; view = view.superview) {
        for (UIGestureRecognizer *other in view.gestureRecognizers) {
            if (other == tap || ![other isKindOfClass:UITapGestureRecognizer.class]) continue;
            if (((UITapGestureRecognizer *)other).numberOfTapsRequired != 1) continue;
            [other requireGestureRecognizerToFail:tap];
        }
    }
}

static char kTapKey, kSeenKey;

// Spotify adds its own recognizers as the player's controllers load, which is not ordered against
// this hook: the count of what stands above the artwork is watched so a later one still yields.
static NSUInteger tapsAbove(UIView *host) {
    NSUInteger count = 0;
    for (UIView *view = host; view; view = view.superview) count += view.gestureRecognizers.count;
    return count;
}

void SGGestureAttach(UIView *host) {
    if (!host) return;
    // The hold has its own switch, so it goes on whether or not the double tap is on.
    SGHoldAttach(host);
    if (!SGFlag(SGKeyGestures, NO)) return;
    UITapGestureRecognizer *tap = objc_getAssociatedObject(host, &kTapKey);
    if (!tap) {
        tap = [[UITapGestureRecognizer alloc] initWithTarget:target() action:@selector(doubleTapped:)];
        tap.numberOfTapsRequired = 2;
        [host addGestureRecognizer:tap];
        objc_setAssociatedObject(host, &kTapKey, tap, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    NSNumber *seen = objc_getAssociatedObject(host, &kSeenKey);
    NSUInteger now = tapsAbove(host);
    if (seen.unsignedIntegerValue == now) return;
    objc_setAssociatedObject(host, &kSeenKey, @(now), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    yieldSingleTaps(host, tap);
}

#pragma mark - hooks

%hook _TtC23NowPlaying_PlatformImpl28StatefulPlayerImplementation
- (id)init {
    id player = %orig;
    sg_player = player;
    return player;
}
%end

// A single tap on the cover is Spotify's way into the tilt mode, the artwork alone in 3D. That is
// the half of a double tap that misses, so while the zones are on it would open on the way to every
// gesture; the tap goes back to Spotify with the switch.
%ctor {
    %init;
    SGRequireClasses(@[@"_TtC23NowPlaying_PlatformImpl28StatefulPlayerImplementation"]);
}
