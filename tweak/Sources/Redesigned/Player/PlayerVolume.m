#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "PlayerVolume.h"

static const CGFloat kGlyph = 28, kTrackHeight = 4, kRowHeight = 22;
static const float kStep = 0.05f;

BOOL SGRVolumeSliderEnabled(void) {
    return SGHidden(SGRKeyVolumeSlider);
}

#pragma mark - the slider

@interface SGRVolumeSlider ()
@property (nonatomic, strong) UIView *track;
@property (nonatomic, strong) UIView *fill;
@property (nonatomic, strong) SGRGlyphView *low;
@property (nonatomic, strong) SGRGlyphView *high;
@end

@implementation SGRVolumeSlider {
    UIPanGestureRecognizer *_pan;
    BOOL _held;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    _low = [[SGRGlyphView alloc] initWithSymbol:@"speaker.fill" pointSize:12 weight:UIImageSymbolWeightMedium];
    _low.tintColor = SGRSecondary();
    [self addSubview:_low];
    _high = [[SGRGlyphView alloc] initWithSymbol:@"speaker.wave.3.fill" pointSize:12 weight:UIImageSymbolWeightMedium];
    _high.tintColor = SGRSecondary();
    [self addSubview:_high];
    _track = [UIView new];
    _track.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.22];
    _track.layer.cornerRadius = kTrackHeight / 2;
    [self addSubview:_track];
    _fill = [UIView new];
    _fill.backgroundColor = SGRPrimary();
    _fill.layer.cornerRadius = kTrackHeight / 2;
    [_track addSubview:_fill];
    _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    [self addGestureRecognizer:_pan];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    self.accessibilityLabel = @"Volume";
    _value = AVAudioSession.sharedInstance.outputVolume;
    return self;
}

- (BOOL)rtl {
    return self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
}

- (CGRect)trackFrame {
    return CGRectMake(kGlyph + 8, (CGRectGetHeight(self.bounds) - kTrackHeight) / 2,
                      MAX(0, CGRectGetWidth(self.bounds) - 2 * (kGlyph + 8)), kTrackHeight);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = CGRectGetHeight(self.bounds);
    _low.frame = CGRectMake(0, (height - 16) / 2, kGlyph, 16);
    _high.frame = CGRectMake(CGRectGetWidth(self.bounds) - kGlyph, (height - 16) / 2, kGlyph, 16);
    _track.frame = [self trackFrame];
    CGRect track = _track.bounds;
    CGFloat width = track.size.width * _value;
    _fill.frame = CGRectMake([self rtl] ? CGRectGetWidth(track) - width : 0, 0, width, track.size.height);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, 0, -10), point);
}

- (void)setValue:(float)value {
    [self setValue:value animated:NO];
}

- (void)setValue:(float)value animated:(BOOL)animated {
    _value = MAX(0, MIN(1, value));
    self.accessibilityValue = [NSString stringWithFormat:@"%ld%%", (long)lround(_value * 100)];
    void (^mark)(void) = ^{
        CGRect track = self->_track.bounds;
        CGFloat width = track.size.width * self->_value;
        self->_fill.frame = CGRectMake([self rtl] ? CGRectGetWidth(track) - width : 0, 0, width, track.size.height);
    };
    if (animated) [UIView animateWithDuration:0.2 animations:mark];
    else mark();
}

- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    self.alpha = enabled ? 1 : 0.35;
    _pan.enabled = enabled;
}

- (void)hold:(BOOL)held {
    _held = held;
}

- (BOOL)panning {
    return _pan.state == UIGestureRecognizerStateBegan || _pan.state == UIGestureRecognizerStateChanged;
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    CGPoint point = [pan locationInView:self];
    CGRect track = [self trackFrame];
    float value = (float)MAX(0, MIN(1, (point.x - CGRectGetMinX(track)) / MAX(1, CGRectGetWidth(track))));
    if ([self rtl]) value = 1 - value;
    BOOL final = pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled;
    [self setValue:value animated:NO];
    if (self.moved) self.moved(value, final);
}

- (void)accessibilityIncrement {
    float value = MIN(1, _value + kStep);
    [self setValue:value animated:YES];
    if (self.moved) self.moved(value, YES);
}

- (void)accessibilityDecrement {
    float value = MAX(0, _value - kStep);
    [self setValue:value animated:YES];
    if (self.moved) self.moved(value, YES);
}
@end

#pragma mark - the system volume

@interface SGRVolumeWatcher : NSObject
@property (nonatomic, weak) SGRVolumeSlider *slider;
+ (instancetype)shared;
- (void)setVolume:(float)volume;
// The offscreen MPVolumeView whose slider is the only thing allowed to set the volume; a row puts it
// in its hierarchy so it works.
- (MPVolumeView *)systemView;
@end

static UISlider *sliderIn(UIView *view) {
    for (UIView *subview in view.subviews) {
        if ([subview isKindOfClass:UISlider.class]) return (UISlider *)subview;
        UISlider *found = sliderIn(subview);
        if (found) return found;
    }
    return nil;
}

@implementation SGRVolumeWatcher {
    MPVolumeView *_system;
    UISlider *_systemSlider;
}

+ (instancetype)shared {
    static SGRVolumeWatcher *watcher;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ watcher = [SGRVolumeWatcher new]; });
    return watcher;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _system = [[MPVolumeView alloc] initWithFrame:CGRectMake(-100, -100, 32, 32)];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    _system.showsRouteButton = NO;
#pragma clang diagnostic pop
    _systemSlider = sliderIn(_system);
    [AVAudioSession.sharedInstance addObserver:self forKeyPath:@"outputVolume" options:NSKeyValueObservingOptionNew context:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(routeChanged:) name:AVAudioSessionRouteChangeNotification object:nil];
    return self;
}

- (MPVolumeView *)systemView {
    return _system;
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if ([keyPath isEqualToString:@"outputVolume"]) {
        float volume = AVAudioSession.sharedInstance.outputVolume;
        [self.slider setValue:volume animated:YES];
    }
}

- (void)routeChanged:(NSNotification *)note {
    [self.slider setValue:AVAudioSession.sharedInstance.outputVolume animated:YES];
}

- (void)setVolume:(float)volume {
    _systemSlider.value = volume;
}
@end

#pragma mark - the row

@interface SGRVolumeRow ()
@property (nonatomic, strong) SGRVolumeSlider *slider;
@end

@implementation SGRVolumeRow

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _slider = [[SGRVolumeSlider alloc] initWithFrame:CGRectZero];
    __weak SGRVolumeRow *weakSelf = self;
    _slider.moved = ^(float value, BOOL final) {
        [SGRVolumeWatcher.shared setVolume:value];
        if (final) [weakSelf.slider hold:NO];
    };
    [self addSubview:_slider];
    MPVolumeView *system = SGRVolumeWatcher.shared.systemView;
    system.frame = CGRectMake(-2, -2, 1, 1);
    system.clipsToBounds = YES;
    [self addSubview:system];
    SGRVolumeWatcher.shared.slider = _slider;
    return self;
}

- (void)fit {
    _slider.frame = self.bounds;
    [_slider setValue:AVAudioSession.sharedInstance.outputVolume animated:NO];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _slider.frame = self.bounds;
}
@end

#pragma mark - in the player

static char kVolumeRowKey;

void SGRVolumeAttachToPlayer(UIView *host, UIView *row) {
    if (!host || !row) return;
    SGRVolumeRow *volume = objc_getAssociatedObject(host, &kVolumeRowKey);
    if (!SGRVolumeSliderEnabled()) {
        [volume removeFromSuperview];
        return;
    }
    if (!volume) {
        volume = [[SGRVolumeRow alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(host, &kVolumeRowKey, volume, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (volume.superview != host) [host addSubview:volume];
    CGFloat width = MIN(CGRectGetWidth(host.bounds) - 2 * SGRSideMargin, 320);
    CGRect drawn = [row convertRect:row.bounds toView:host];
    CGFloat y = MAX(0, CGRectGetMinY(drawn) - kRowHeight - SGRGrid);
    volume.frame = CGRectMake(round((CGRectGetWidth(host.bounds) - width) / 2), round(y), width, kRowHeight);
    [volume fit];
}
