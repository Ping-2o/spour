// Seek tap: a tap or drag anywhere along the player's progress slider seeks there, instead of only
// the thumb being draggable. The watcher is a gesture of its own so it can read the whole track while
// Spotify's slider keeps its own tracking; it sets the slider's value and sends value changed, which
// is what the player already listens for.
//
// The host is the duration unit the redesign already styles (PlayerControls.x): on each layout the
// first UISlider under it gets one watcher. No slider under it means nothing is attached; the class is
// in the tree only as an accessibility id in the notes, so a device log says which view it lands on.
#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"

@interface SGRSeekTapWatcher : UIGestureRecognizer
@property (nonatomic, weak) UISlider *slider;
@property (nonatomic, weak) UIView *taken;
@property (nonatomic, weak) UIView *remaining;
- (BOOL)takes:(UIView *)view;
@end

@implementation SGRSeekTapWatcher {
    UITouch *_touch;
    CGPoint _start;
}

- (BOOL)takes:(UIView *)view {
    return [view isKindOfClass:UISlider.class];
}

- (void)seekTo:(CGFloat)x {
    UISlider *slider = self.slider;
    if (!slider) return;
    CGFloat width = MAX(1, CGRectGetWidth(slider.bounds));
    float fraction = (float)MAX(0, MIN(1, x / width));
    float value = slider.minimumValue + fraction * (slider.maximumValue - slider.minimumValue);
    [slider setValue:value animated:NO];
    [slider sendActionsForControlEvents:UIControlEventValueChanged];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = touches.anyObject;
    UISlider *slider = self.slider;
    if (!touch || !slider) return;
    CGPoint point = [touch locationInView:slider];
    if (!CGRectContainsPoint(CGRectInset(slider.bounds, -8, -12), point)) return;
    _touch = touch;
    _start = point;
    self.state = UIGestureRecognizerStateBegan;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_touch || ![touches containsObject:_touch]) return;
    CGPoint point = [_touch locationInView:self.slider];
    if (fabs(point.x - _start.x) < 6) return;
    [self seekTo:point.x];
    self.state = UIGestureRecognizerStateChanged;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_touch && [touches containsObject:_touch]) {
        [self seekTo:[_touch locationInView:self.slider].x];
        self.state = UIGestureRecognizerStateEnded;
    }
    _touch = nil;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _touch = nil;
    self.state = UIGestureRecognizerStateCancelled;
}

- (void)reset {
    [super reset];
    _touch = nil;
}

- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other {
    return [other isKindOfClass:UITapGestureRecognizer.class];
}

@end

static UISlider *sliderIn(UIView *view) {
    for (UIView *sub in view.subviews) {
        if ([sub isKindOfClass:UISlider.class]) return (UISlider *)sub;
        UISlider *found = sliderIn(sub);
        if (found) return found;
    }
    return nil;
}

static char kSeekKey;

%hook _TtC20NowPlaying_ModesImpl19DurationElementUnit
- (void)layoutSubviews {
    %orig;
    UIView *host = (UIView *)self;
    UISlider *slider = sliderIn(host);
    if (!slider || objc_getAssociatedObject(slider, &kSeekKey)) return;
    SGRSeekTapWatcher *watcher = [[SGRSeekTapWatcher alloc] initWithTarget:nil action:NULL];
    watcher.slider = slider;
    watcher.cancelsTouchesInView = NO;
    [slider addGestureRecognizer:watcher];
    objc_setAssociatedObject(slider, &kSeekKey, watcher, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGLog(@"seek tap: attached to %@ %.0fx%.0f", NSStringFromClass(slider.class), slider.bounds.size.width, slider.bounds.size.height);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC20NowPlaying_ModesImpl19DurationElementUnit"]);
}
