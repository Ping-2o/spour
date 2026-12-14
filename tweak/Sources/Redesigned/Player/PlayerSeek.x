// Seek: a touch anywhere along the player's progress area seeks there. The gesture is the mod's own,
// attached to the player's view rather than to a control of Spotify's, because 9.2.8 would not give up
// its progress control to a search (device report, 2026-12: dragging did nothing), and the old hook sat
// on DurationElementUnit's -layoutSubviews, which a view controller never receives.
//
// The band is the widest progress control under the player when there is one (a UISlider, or a class
// named for a ProgressBar, Slider or Scrubber), otherwise the row the duration labels sit in, otherwise
// the footer row, otherwise a band above the home indicator. X maps to a position over the band's
// width and SPTPlayerState.duration; every move seeks (at most every kSeekThrottle) and the end seeks
// once more. A line and a time label follow the finger.
//
// Spotify's own tracking is kept: the gesture never cancels or delays touches, and it never prevents
// another gesture (canPreventGestureRecognizer: NO, and its delegate allows simultaneous recognition).
// Over a band that is only the footer, a touch on a control is left alone entirely, so the buttons in
// it still do their own thing.
//
// The attach logs once per player view: its class and frame, the band and what the band was read from.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"

static const NSTimeInterval kSeekThrottle = 0.06;

#pragma mark - the time following the finger

@interface SGRSeekHUD : UIView
@property (nonatomic, strong) UIView *line;
@property (nonatomic, strong) UILabel *time;
- (void)showAtX:(CGFloat)x band:(CGRect)band duration:(double)duration position:(double)position;
- (void)hide;
@end

@implementation SGRSeekHUD

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.backgroundColor = UIColor.clearColor;
    self.hidden = YES;

    _line = [[UIView alloc] initWithFrame:CGRectZero];
    _line.backgroundColor = UIColor.whiteColor;
    _line.layer.cornerRadius = 1;
    [self addSubview:_line];

    _time = [[UILabel alloc] initWithFrame:CGRectZero];
    _time.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
    _time.textColor = UIColor.whiteColor;
    _time.textAlignment = NSTextAlignmentCenter;
    _time.backgroundColor = [UIColor colorWithWhite:0 alpha:0.72];
    _time.layer.cornerRadius = 8;
    _time.layer.masksToBounds = YES;
    [self addSubview:_time];
    return self;
}

- (void)showAtX:(CGFloat)x band:(CGRect)band duration:(double)duration position:(double)position {
    self.hidden = NO;
    self.alpha = 1;
    CGFloat width = CGRectGetWidth(self.bounds);
    _line.frame = CGRectMake(round(x) - 1, CGRectGetMinY(band), 2, CGRectGetHeight(band));
    NSInteger at = MAX(0, (NSInteger)position), of = MAX(0, (NSInteger)duration);
    _time.text = [NSString stringWithFormat:@"%ld:%02ld / %ld:%02ld", (long)(at / 60), (long)(at % 60), (long)(of / 60), (long)(of % 60)];
    [_time sizeToFit];
    CGRect frame = _time.frame;
    frame.size.height += 8;
    frame.size.width += 16;
    CGFloat y = CGRectGetMinY(band) - CGRectGetHeight(frame) - 6;
    if (y < 4) y = CGRectGetMaxY(band) + 6;
    frame.origin = CGPointMake(MIN(MAX(8, x - CGRectGetWidth(frame) / 2), MAX(8, width - CGRectGetWidth(frame) - 8)), y);
    _time.frame = frame;
}

- (void)hide {
    if (self.hidden) return;
    [UIView animateWithDuration:0.18 animations:^{ self.alpha = 0; } completion:^(BOOL done) { self.alpha = 1; self.hidden = YES; }];
}

@end

#pragma mark - the gesture

@interface SGRSeekGesture : UIGestureRecognizer
@property (nonatomic) CGRect band;
@property (nonatomic) BOOL overProgress;
@property (nonatomic, weak) UISlider *slider;
@property (nonatomic, weak) SGRSeekHUD *hud;
@end

@implementation SGRSeekGesture {
    UITouch *_touch;
    CFTimeInterval _last;
}

- (void)preview:(CGFloat)x seek:(BOOL)seek {
    SPTPlayerState *state = SGPlayerState();
    if (!state) return;
    CGRect band = self.band;
    CGFloat width = MAX(1, CGRectGetWidth(band));
    CGFloat t = MIN(1, MAX(0, (x - CGRectGetMinX(band)) / width));
    double position = MAX(0, MIN(state.duration, state.duration * t));
    [self.hud showAtX:x band:band duration:state.duration position:position];
    if (!seek || state.duration <= 0) return;
    id<SPTPlayer> player = SGPlayer();
    if (!player) return;
    [player seekTo:position];
    UISlider *slider = self.slider;
    if (slider && !slider.isTracking) [slider setValue:(float)position animated:NO];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    UITouch *touch = touches.anyObject;
    UIView *host = self.view;
    if (!touch || !host) return;
    CGPoint point = [touch locationInView:host];
    if (!CGRectContainsPoint(self.band, point)) return;
    // A band that is only the footer sits over its buttons: those keep the touch.
    if (!self.overProgress) {
        UIView *hit = [host hitTest:point withEvent:event];
        for (UIView *view = hit; view; view = view.superview) {
            if ([view isKindOfClass:UIControl.class]) return;
            if (view == host) break;
        }
    }
    _touch = touch;
    _last = 0;
    self.state = UIGestureRecognizerStateBegan;
    [self preview:point.x seek:NO];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_touch || ![touches containsObject:_touch]) return;
    CFTimeInterval now = CACurrentMediaTime();
    CGPoint point = [_touch locationInView:self.view];
    BOOL seek = now - _last >= kSeekThrottle;
    if (seek) _last = now;
    [self preview:point.x seek:seek];
    self.state = UIGestureRecognizerStateChanged;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_touch && [touches containsObject:_touch]) {
        [self preview:[_touch locationInView:self.view].x seek:YES];
        self.state = UIGestureRecognizerStateEnded;
    }
    _touch = nil;
    [self.hud hide];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _touch = nil;
    self.state = UIGestureRecognizerStateCancelled;
    [self.hud hide];
}

- (void)reset {
    [super reset];
    _touch = nil;
}

// The mod's gesture never stops Spotify's own.
- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}

@end

@interface SGRSeekDelegate : NSObject <UIGestureRecognizerDelegate>
@end

@implementation SGRSeekDelegate
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}
@end

#pragma mark - finding the band

static BOOL progressLike(UIView *view) {
    if (view.hidden || view.alpha < 0.05 || view.bounds.size.width < 100) return NO;
    NSString *name = NSStringFromClass(view.class);
    if ([name containsString:@"Volume"] || [view.accessibilityIdentifier.lowercaseString containsString:@"volume"]) return NO;
    // The volume row keeps a UISlider of Spotify's inside it: that one is not the track.
    for (UIView *parent = view.superview; parent; parent = parent.superview) {
        if ([NSStringFromClass(parent.class) containsString:@"Volume"]) return NO;
    }
    return [view isKindOfClass:UISlider.class] || [name containsString:@"ProgressBar"] || [name containsString:@"Slider"]
        || [name containsString:@"Scrubber"] || [name containsString:@"Trimmer"];
}

static UIView *progressIn(UIView *root) {
    __block UIView *best = nil;
    __block CGFloat bestScore = 0;
    SGForEachView(root, ^(UIView *view) {
        if (!progressLike(view)) return;
        NSString *name = NSStringFromClass(view.class);
        CGFloat score = view.bounds.size.width;
        if ([name containsString:@"ProgressBar"] || [name containsString:@"Scrubber"] || [name containsString:@"Trimmer"]) score += 1000;
        else if ([view isKindOfClass:UISlider.class]) score += 400;
        if (score > bestScore) {
            bestScore = score;
            best = view;
        }
    });
    return best;
}

static UILabel *labelFor(UIView *root, NSString *identifier) {
    UIView *found = SGRFindByIdentifier(root, identifier, NULL);
    if ([found isKindOfClass:UILabel.class]) return (UILabel *)found;
    __block UILabel *label = nil;
    SGForEachView(found ?: root, ^(UIView *view) {
        if (!label && [view isKindOfClass:UILabel.class]) label = (UILabel *)view;
    });
    return label;
}

static UISlider *sliderUnder(UIView *view) {
    if ([view isKindOfClass:UISlider.class]) return (UISlider *)view;
    for (UIView *sub in view.subviews) {
        UISlider *found = sliderUnder(sub);
        if (found) return found;
    }
    return nil;
}

// The band x is mapped over, in `host`'s coordinates, and where it came from.
static CGRect seekBandIn(UIView *host, BOOL *overProgress, UISlider **slider) {
    *overProgress = NO;
    *slider = nil;
    UIView *progress = progressIn(host);
    if (progress) {
        CGRect track = [progress convertRect:progress.bounds toView:host];
        CGFloat height = MAX(44, CGRectGetHeight(track) + 20);
        *overProgress = YES;
        *slider = sliderUnder(progress);
        return CGRectMake(CGRectGetMinX(track), CGRectGetMidY(track) - height / 2, MAX(1, CGRectGetWidth(track)), height);
    }
    UILabel *taken = labelFor(host, @"now-playing-time-take-label-internal") ?: labelFor(host, @"now-playing-time-take-label");
    UILabel *remaining = labelFor(host, @"now-playing-time-remaning-label-internal") ?: labelFor(host, @"now-playing-time-remaning-label");
    if (taken && remaining) {
        CGRect a = [taken convertRect:taken.bounds toView:host], b = [remaining convertRect:remaining.bounds toView:host];
        CGFloat minX = MAX(0, MIN(CGRectGetMinX(a), CGRectGetMinX(b)) - 12);
        CGFloat maxX = MIN(CGRectGetWidth(host.bounds), MAX(CGRectGetMaxX(a), CGRectGetMaxX(b)) + 12);
        *overProgress = YES;
        return CGRectMake(minX, (CGRectGetMidY(a) + CGRectGetMidY(b)) / 2 - 22, MAX(1, maxX - minX), 44);
    }
    UIView *queue = SGRFindByIdentifier(host, @"QueueButtonNowPlaying", NULL);
    if (queue) {
        CGRect row = [queue convertRect:queue.bounds toView:host];
        return CGRectMake(0, CGRectGetMidY(row) - 22, CGRectGetWidth(host.bounds), 44);
    }
    UIEdgeInsets safe = host.safeAreaInsets;
    CGFloat bottom = CGRectGetHeight(host.bounds) - safe.bottom;
    return CGRectMake(0, MAX(0, bottom - 76), CGRectGetWidth(host.bounds), 44);
}

#pragma mark - attaching

static char kSeekKey, kHUDKey, kDelegateKey;
static __weak UIView *sg_loggedHost;

static void dumpUnits(UIView *host) {
    static __weak UIView *dumped;
    if (dumped == host) return;
    dumped = host;
    SGLog(@"redesign player: hierarchy under %@ %@", NSStringFromClass(host.class), NSStringFromCGRect(host.bounds));
    SGForEachView(host, ^(UIView *view) {
        NSString *name = NSStringFromClass(view.class);
        BOOL interesting = [name containsString:@"Unit"] || [name containsString:@"Slider"] || [name containsString:@"Progress"]
            || [name containsString:@"Footer"] || [name containsString:@"Duration"] || [name containsString:@"Playback"]
            || [name containsString:@"Header"] || [name containsString:@"Scrubber"] || [name containsString:@"Trimmer"]
            || [view isKindOfClass:UISlider.class];
        if (!interesting) return;
        SGLog(@"redesign player:   %@ %@ hidden %d alpha %.2f", name, NSStringFromCGRect([view convertRect:view.bounds toView:host]), view.hidden, view.alpha);
    });
}

static void attachSeek(UIView *host) {
    if (!host) return;
    dumpUnits(host);
    BOOL overProgress = NO;
    UISlider *slider = nil;
    CGRect band = seekBandIn(host, &overProgress, &slider);
    if (CGRectIsEmpty(band)) return;

    SGRSeekGesture *gesture = objc_getAssociatedObject(host, &kSeekKey);
    if (!gesture) {
        gesture = [[SGRSeekGesture alloc] initWithTarget:nil action:NULL];
        gesture.cancelsTouchesInView = NO;
        gesture.delaysTouchesBegan = NO;
        gesture.delaysTouchesEnded = NO;
        SGRSeekDelegate *delegate = [SGRSeekDelegate new];
        gesture.delegate = delegate;
        objc_setAssociatedObject(host, &kDelegateKey, delegate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [host addGestureRecognizer:gesture];
        objc_setAssociatedObject(host, &kSeekKey, gesture, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    gesture.band = band;
    gesture.overProgress = overProgress;
    gesture.slider = slider;

    SGRSeekHUD *hud = objc_getAssociatedObject(host, &kHUDKey);
    if (!hud) {
        hud = [[SGRSeekHUD alloc] initWithFrame:host.bounds];
        hud.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [host addSubview:hud];
        objc_setAssociatedObject(host, &kHUDKey, hud, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    hud.frame = host.bounds;
    gesture.hud = hud;

    if (sg_loggedHost != host) {
        sg_loggedHost = host;
        SGLog(@"seek: gesture on %@ %@, band %@ (%@), slider %@", NSStringFromClass(host.class), NSStringFromCGRect(host.bounds),
              NSStringFromCGRect(band), overProgress ? @"progress area" : @"footer fallback",
              slider ? NSStringFromClass(slider.class) : @"none");
    }
}

static UIView *playerViewFor(UIView *view) {
    for (UIResponder *next = view.nextResponder; next; next = next.nextResponder) {
        if (![next isKindOfClass:UIViewController.class]) continue;
        UIView *candidate = ((UIViewController *)next).viewIfLoaded;
        if (candidate && candidate.bounds.size.height > 300) return candidate;
    }
    return nil;
}

%hook _TtC19NowPlaying_ViewImpl24NowPlayingViewController
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    if (!host || host.bounds.size.height < 300) return;
    attachSeek(host);
}
%end

// The duration unit lays out after the player does as Spotify fills the row in, so it is asked again
// from there. This is a view controller method: -layoutSubviews (what stood here before) never ran.
%hook _TtC20NowPlaying_ModesImpl19DurationElementUnit
- (void)viewDidLayoutSubviews {
    %orig;
    UIView *host = ((UIViewController *)self).viewIfLoaded;
    attachSeek(playerViewFor(host));
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[
        @"_TtC19NowPlaying_ViewImpl24NowPlayingViewController",
        @"_TtC20NowPlaying_ModesImpl19DurationElementUnit",
    ]);
}
