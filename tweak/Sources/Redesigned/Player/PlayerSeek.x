// Seek: a tap or drag anywhere along the player's progress track seeks there, and a real UISlider
// under it is moved too. The watcher is a gesture of its own, so it reads the whole track while
// Spotify's own slider keeps its tracking; it never cancels touches and never prevents another
// gesture.
//
// The host is the duration unit the redesign already styles (PlayerControls.x). On each layout its
// widest low view is the track - a UISlider if there is one, otherwise whatever wide, flat view the
// slider is drawn in. The attach logs the class and size once, so a device says what it found, and
// when nothing wide enough is there it says that too.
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
    CFTimeInterval _last;
}

- (BOOL)takes:(UIView *)view {
    if (!view) return NO;
    CGSize size = view.bounds.size;
    return [view isKindOfClass:UISlider.class] || (size.width >= 120 && size.height <= 44);
}

- (UIView *)host {
    return self.taken ?: self.view;
}

- (void)seek:(CGFloat)x {
    UIView *host = [self host];
    SPTPlayerState *state = SGPlayerState();
    id<SPTPlayer> player = SGPlayer();
    if (!host || !state || !player || state.duration <= 0) return;
    CGFloat width = MAX(1, CGRectGetWidth(host.bounds));
    double position = MAX(0, MIN(state.duration, state.duration * x / width));
    [player seekTo:position];
    UISlider *slider = self.slider;
    if (slider) [slider setValue:(float)position animated:NO];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = touches.anyObject;
    UIView *host = [self host];
    if (!touch || !host) return;
    CGPoint point = [touch locationInView:host];
    if (!CGRectContainsPoint(CGRectInset(host.bounds, -8, -12), point)) return;
    _touch = touch;
    _start = point;
    _last = 0;
    self.state = UIGestureRecognizerStateBegan;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_touch || ![touches containsObject:_touch]) return;
    CFTimeInterval now = CACurrentMediaTime();
    if (now - _last < 0.08) return;
    _last = now;
    [self seek:[_touch locationInView:[self host]].x];
    self.state = UIGestureRecognizerStateChanged;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_touch && [touches containsObject:_touch]) {
        [self seek:[_touch locationInView:[self host]].x];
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
    return NO;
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

static UIView *trackIn(UIView *root) {
    UISlider *slider = sliderIn(root);
    if (slider) return slider;
    __block UIView *best = nil;
    __block CGFloat bestScore = 0;
    SGForEachView(root, ^(UIView *view) {
        if (view.hidden || view.alpha < 0.05) return;
        CGSize size = view.bounds.size;
        if (size.width < 120 || size.height > 44) return;
        CGFloat score = size.width * MIN(size.width / MAX(1, size.height), 30);
        if (score > bestScore) {
            bestScore = score;
            best = view;
        }
    });
    return best;
}

static char kSeekKey;
static __weak UIView *sg_loggedHost;

%hook _TtC20NowPlaying_ModesImpl19DurationElementUnit
- (void)layoutSubviews {
    %orig;
    UIView *host = (UIView *)self;
    UIView *track = trackIn(host);
    if (!track) {
        if (sg_loggedHost != host) {
            sg_loggedHost = host;
            SGLog(@"seek: no progress track under %@ %.0fx%.0f", NSStringFromClass(host.class),
                  host.bounds.size.width, host.bounds.size.height);
        }
        return;
    }
    if (objc_getAssociatedObject(track, &kSeekKey)) return;
    SGRSeekTapWatcher *watcher = [[SGRSeekTapWatcher alloc] initWithTarget:nil action:NULL];
    watcher.taken = track;
    watcher.slider = sliderIn(track);
    watcher.cancelsTouchesInView = NO;
    [track addGestureRecognizer:watcher];
    objc_setAssociatedObject(track, &kSeekKey, watcher, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    SGLog(@"seek: attached to %@ %.0fx%.0f (slider %@)", NSStringFromClass(track.class), track.bounds.size.width,
          track.bounds.size.height, watcher.slider ? @"yes" : @"no");
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC20NowPlaying_ModesImpl19DurationElementUnit"]);
}
