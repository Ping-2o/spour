// The bar's swipe: see BarSwipe.h. Ported from Chroma's SGRBarSwipe; the state machine is read
// from its ivars (driving, opened, fired, running, target, action).
#import "BarSwipe.h"

@implementation SGRBarSwipe {
    BOOL _driving;
    BOOL _opened;
    BOOL _fired;
    NSInteger _running;
    __unsafe_unretained id _target;
    SEL _action;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return !_driving || recognizer.state == UIGestureRecognizerStateBegan;
}

// A sideways swipe waits for the vertical one: a finger going up must open the player, not page.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)recognizer shouldRequireFailureOfGestureRecognizer:(UIGestureRecognizer *)other {
    if (![recognizer isKindOfClass:UISwipeGestureRecognizer.class] || ![other isKindOfClass:UISwipeGestureRecognizer.class]) return NO;
    UISwipeGestureRecognizerDirection mine = ((UISwipeGestureRecognizer *)recognizer).direction;
    UISwipeGestureRecognizerDirection theirs = ((UISwipeGestureRecognizer *)other).direction;
    BOOL mineSideways = (mine & (UISwipeGestureRecognizerDirectionLeft | UISwipeGestureRecognizerDirectionRight)) != 0;
    BOOL theirsUp = theirs == UISwipeGestureRecognizerDirectionUp;
    return mineSideways && theirsUp;
}

- (BOOL)hand:(UIGestureRecognizer *)hand began:(BOOL)began {
    if (began && _driving) return NO;
    _driving = began;
    if (!began) {
        _opened = NO;
        _fired = NO;
        _running = 0;
        if (self.dragging) self.dragging(NO);
    }
    return YES;
}

- (void)otherSwiped:(UIGestureRecognizer *)other state:(NSInteger)state {
    if (state == UIGestureRecognizerStateBegan) {
        _running++;
        if (self.dragging) self.dragging(YES);
    } else if (state == UIGestureRecognizerStateEnded || state == UIGestureRecognizerStateCancelled) {
        _running = MAX(0, _running - 1);
        if (!_running && self.dragging) self.dragging(NO);
    }
}

- (void)swiped:(UISwipeGestureRecognizer *)swipe {
    if (swipe.state != UIGestureRecognizerStateEnded) return;
    NSInteger direction = (NSInteger)swipe.direction;
    if (direction == (NSInteger)UISwipeGestureRecognizerDirectionUp) {
        if (_fired) return;
        _fired = YES;
        _opened = YES;
        if (self.capsuleAction) self.capsuleAction();
        return;
    }
    if (self.other) self.other(direction);
}

@end
