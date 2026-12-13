// Hold either side of the cover to seek: the longer it is held, the further it goes, at the speed the
// page sets. Spotify's own player answers a drag on the artwork by scrolling to the cards below and a
// sideways swipe by changing track, so a hold is what is left free, and it only acts while the finger
// stays put.
#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Haptics/Haptics.h"
#import "Headers/SPTPlayer.h"
#import "Gestures.h"

// How often the hold seeks, and how long it waits before it starts.
static const NSTimeInterval kHoldTick = 0.05;
static const NSTimeInterval kHoldDelay = 0.35;

@interface SGHoldTarget : NSObject <UIGestureRecognizerDelegate>
@end

@implementation SGHoldTarget {
    NSInteger _side;
    NSTimer *_timer;
    BOOL _atEdge;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    return SGFlag(SGKeyGestureHold, NO);
}

- (BOOL)gestureRecognizerShouldBegin:(UILongPressGestureRecognizer *)gesture {
    if (!SGFlag(SGKeyGestureHold, NO)) return NO;
    UIView *host = gesture.view;
    if (!host || !SGPlayer()) return NO;
    CGPoint point = [gesture locationInView:host];
    _side = point.x < CGRectGetMidX(host.bounds) ? -1 : 1;
    _atEdge = NO;
    return YES;
}

- (void)held:(UILongPressGestureRecognizer *)gesture {
    if (gesture.state == UIGestureRecognizerStateBegan) {
        SGPlayFeedback(SGFeedbackGrab);
        [self seek];
        _timer = [NSTimer timerWithTimeInterval:kHoldTick target:self selector:@selector(tick) userInfo:nil repeats:YES];
        [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    } else if (gesture.state == UIGestureRecognizerStateEnded || gesture.state == UIGestureRecognizerStateCancelled || gesture.state == UIGestureRecognizerStateFailed) {
        [_timer invalidate];
        _timer = nil;
        if (gesture.state != UIGestureRecognizerStateFailed) SGPlayFeedback(SGFeedbackRelease);
    }
}

- (void)tick {
    [self seek];
}

- (void)seek {
    id<SPTPlayer> player = SGPlayer();
    SPTPlayerState *state = player.state;
    if (!player || !state || state.restrictions.disallowSeeking) return;
    // Seconds of song a second held, as the page set it.
    NSInteger rate = MAX(1, MIN(12, SGInt(SGKeyGestureHoldSpeed, 4)));
    double duration = state.duration;
    double position = state.position + _side * (double)rate * kHoldTick;
    BOOL edge = position <= 0 || (duration > 0 && position >= duration);
    if (duration > 0) position = MAX(0, MIN(duration, position));
    else position = MAX(0, position);
    [player seekTo:position];
    if (edge && !_atEdge) SGPlayFeedback(SGFeedbackEdge);
    _atEdge = edge;
}

@end

static SGHoldTarget *holdTarget(void) {
    static SGHoldTarget *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGHoldTarget new]; });
    return shared;
}

static char kHoldKey;

void SGHoldAttach(UIView *host) {
    if (!host) return;
    if (objc_getAssociatedObject(host, &kHoldKey)) return;
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:holdTarget() action:@selector(held:)];
    hold.minimumPressDuration = kHoldDelay;
    hold.delegate = holdTarget();
    hold.cancelsTouchesInView = NO;
    [host addGestureRecognizer:hold];
    objc_setAssociatedObject(host, &kHoldKey, hold, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGLog(@"gestures: hold attached");
}
