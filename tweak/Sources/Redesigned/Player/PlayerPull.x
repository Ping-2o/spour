#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/NowPlayingBar/NowPlayingBar.h"
#import "PlayerMini.h"
#import "PlayerPull.h"

static __weak UIView *sg_bar;

BOOL SGRPlayerPullEnabled(void) {
    return SGRDragOpenEnabled();
}

static SGRMiniPlayer *miniIn(UIView *bar) {
    for (UIView *view in bar.subviews) {
        if ([view isKindOfClass:SGRMiniPlayer.class]) return (SGRMiniPlayer *)view;
    }
    return nil;
}

// The bar's own control, the widest one a tap reaches: sending it a touch up inside is the same as a
// finger on the bar, so whatever Spotify does to open the player does it.
static UIControl *controlUnder(UIView *root) {
    __block UIControl *best = nil;
    __block CGFloat bestArea = 0;
    SGForEachView(root, ^(UIView *view) {
        if (![view isKindOfClass:UIControl.class]) return;
        if (!view.userInteractionEnabled || view.hidden || view.alpha < 0.05) return;
        UIControl *control = (UIControl *)view;
        if (control.allTargets.count == 0) return;
        CGFloat area = CGRectGetWidth(view.bounds) * CGRectGetHeight(view.bounds);
        if (area > bestArea) {
            bestArea = area;
            best = control;
        }
    });
    return best;
}

BOOL SGRPlayerPullOpen(void) {
    UIControl *control = controlUnder(sg_bar);
    if (!control) {
        SGLog(@"drag open: the bar has no control to open the player");
        return NO;
    }
    [control sendActionsForControlEvents:UIControlEventTouchUpInside];
    return YES;
}

BOOL SGRPlayerPullClose(void) {
    UIViewController *top = SGTopController();
    if (!top.presentingViewController) return NO;
    [top dismissViewControllerAnimated:YES completion:nil];
    return YES;
}

@implementation SGRPlayerPull {
    BOOL _fired;
    CGRect _barRest;
}

+ (instancetype)shared {
    static SGRPlayerPull *pull;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ pull = [SGRPlayerPull new]; });
    return pull;
}

- (void)pulled:(UIPanGestureRecognizer *)pan {
    UIView *bar = pan.view;
    if (!bar || !SGRPlayerPullEnabled()) return;
    CGPoint move = [pan translationInView:bar.window ?: bar];
    CGPoint speed = [pan velocityInView:bar.window ?: bar];
    SGRMiniPlayer *mini = miniIn(bar);
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            _barRest = bar.frame;
            break;
        case UIGestureRecognizerStateChanged: {
            CGFloat up = MAX(0, -move.y);
            if (mini) [mini pull:MIN(up, 140) width:MAX(1, CGRectGetWidth(bar.bounds))];
            else {
                CGRect frame = _barRest;
                frame.origin.y += MAX(-90, move.y) * 0.25;
                bar.frame = frame;
            }
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            BOOL up = move.y < -60 || speed.y < -500;
            _fired = up;
            if (mini) [mini pull:0 width:MAX(1, CGRectGetWidth(bar.bounds))];
            else if (!CGRectIsEmpty(_barRest)) bar.frame = _barRest;
            if (up) SGRPlayerPullOpen();
            break;
        }
        default:
            break;
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if (![gesture isKindOfClass:UIPanGestureRecognizer.class] || !gesture.view) return NO;
    CGPoint speed = [(UIPanGestureRecognizer *)gesture velocityInView:gesture.view];
    return speed.y < 0 && fabs(speed.y) > fabs(speed.x);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    // Never waits on another: the bar's tap is not a gesture it could lose to.
    return NO;
}

@end

static char kPullKey;

static void attachToBar(UIView *bar) {
    if (!bar || !SGRPlayerPullEnabled()) return;
    if (objc_getAssociatedObject(bar, &kPullKey)) return;
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:SGRPlayerPull.shared action:@selector(pulled:)];
    pan.delegate = SGRPlayerPull.shared;
    pan.cancelsTouchesInView = NO;
    [bar addGestureRecognizer:pan];
    objc_setAssociatedObject(bar, &kPullKey, pan, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

%hook _TtC18NowPlaying_BarImpl36NowPlayingBarContainerViewController
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *view = ((UIViewController *)self).view;
    sg_bar = view;
    attachToBar(view);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC18NowPlaying_BarImpl36NowPlayingBarContainerViewController"]);
}
