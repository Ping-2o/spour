#import <QuartzCore/QuartzCore.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Sing/SGSingController.h"
#import "PlayerMixer.h"

enum { kLEDs = 24 };

@protocol SGRMixerTickable <NSObject>
- (void)tick:(CADisplayLink *)link;
@end

static UIColor *ledColor(NSInteger index, NSInteger count) {
    CGFloat t = count > 1 ? (CGFloat)index / (count - 1) : 0;
    if (t < 0.75) return [UIColor colorWithRed:0.22 green:0.88 blue:0.48 alpha:1];
    if (t < 0.9) return [UIColor colorWithRed:0.98 green:0.80 blue:0.20 alpha:1];
    return [UIColor colorWithRed:1 green:0.32 blue:0.28 alpha:1];
}

#pragma mark - the fader

@implementation SGRMixerFader {
    CALayer *_cap;
    NSMutableArray<CALayer *> *_leds;
    NSInteger _ledState[kLEDs];
    NSInteger _ledCount;
    CGFloat _centreX, _travelTop, _travelBottom, _slotBottom;
    UIColor *_accent;
    BOOL _bloom;
    float _raw, _db;
    double _lastY, _grabX, _lastTick;
    NSInteger _lastStep, _hold;
    double _holdAt;
    BOOL _compact, _audible, _muted, _dragging;
    float _value;
    NSString *_name;
    void (^_changed)(float);
    void (^_grabbed)(SGRMixerFader *);
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.multipleTouchEnabled = NO;
    _leds = [NSMutableArray array];
    _ledCount = kLEDs;
    for (NSInteger index = 0; index < kLEDs; index++) {
        CALayer *led = [CALayer layer];
        led.backgroundColor = ledColor(index, kLEDs).CGColor;
        led.cornerRadius = 1.2;
        led.opacity = 0.15;
        [self.layer addSublayer:led];
        [_leds addObject:led];
        _ledState[index] = 0;
    }
    _cap = [CALayer layer];
    _cap.backgroundColor = UIColor.whiteColor.CGColor;
    _cap.cornerRadius = 1.5;
    _cap.shadowColor = UIColor.whiteColor.CGColor;
    _cap.shadowRadius = 4;
    _cap.shadowOpacity = 0.5;
    [self.layer addSublayer:_cap];
    _value = 1;
    _audible = YES;
    _travelTop = 12;
    _travelBottom = MAX(12, CGRectGetHeight(frame) - 12);
    SGRMixerPan *pan = [[SGRMixerPan alloc] initWithTarget:self action:@selector(panned:)];
    [self addGestureRecognizer:pan];
    UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(doubleTapped)];
    doubleTap.numberOfTapsRequired = 2;
    [self addGestureRecognizer:doubleTap];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    return self;
}

- (void)setName:(NSString *)name {
    _name = [name copy];
    self.accessibilityLabel = name;
    [self describe];
}

- (NSString *)name {
    return _name;
}

- (BOOL)audible {
    return _audible && !_muted;
}

- (BOOL)muted {
    return _muted;
}

- (BOOL)dragging {
    return _dragging;
}

- (void)setAccent:(UIColor *)accent {
    _accent = accent;
    _cap.backgroundColor = (accent ?: UIColor.whiteColor).CGColor;
}

- (double)yForValue:(float)value {
    value = MAX(0, MIN(1, value));
    return _travelBottom + (_travelTop - _travelBottom) * value;
}

- (void)placeTravelTop:(double)top bottom:(double)bottom slotBottom:(double)slotBottom centreX:(double)x leds:(NSInteger)leds ys:(const double *)ys {
    _travelTop = top;
    _travelBottom = bottom;
    _slotBottom = slotBottom;
    _centreX = x;
    _ledCount = MIN(kLEDs, MAX(1, leds));
    for (NSInteger index = 0; index < kLEDs; index++) {
        CALayer *led = _leds[index];
        if (index >= _ledCount) {
            led.hidden = YES;
            continue;
        }
        led.hidden = NO;
        CGFloat y = ys ? ys[index] : (_travelBottom - index * (_travelBottom - _travelTop) / MAX(1, _ledCount - 1));
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        led.frame = CGRectMake(_centreX - 8, y, 16, 2.4);
        [CATransaction commit];
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _cap.frame = CGRectMake(_centreX - 22, [self yForValue:_value] - 1.5, 44, 3);
    [CATransaction commit];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (_ledCount <= 0) return;
    _centreX = CGRectGetMidX(self.bounds);
    _travelTop = 14;
    _travelBottom = CGRectGetHeight(self.bounds) - 14;
    double ys[kLEDs];
    for (NSInteger index = 0; index < _ledCount; index++) {
        ys[index] = _travelBottom - index * (_travelBottom - _travelTop) / MAX(1, _ledCount - 1);
    }
    [self placeTravelTop:_travelTop bottom:_travelBottom slotBottom:_travelBottom centreX:_centreX leds:_ledCount ys:ys];
}

- (void)setValue:(float)value {
    [self setValue:value animated:NO];
}

- (void)setValue:(float)value animated:(BOOL)animated {
    _value = MAX(0, MIN(1, value));
    _db = 20 * log10(MAX(0.001, _value));
    _raw = _value;
    NSInteger lit = lround(_value * _ledCount);
    [CATransaction begin];
    [CATransaction setDisableActions:!animated];
    if (animated) [CATransaction setAnimationDuration:0.18];
    _cap.position = CGPointMake(_centreX, [self yForValue:_value]);
    for (NSInteger index = 0; index < _ledCount; index++) {
        CALayer *led = _leds[index];
        led.opacity = index < lit ? 1 : 0.15;
        _ledState[index] = index < lit ? 1 : 0;
    }
    [CATransaction commit];
    [self describe];
}

- (void)setAudible:(BOOL)audible {
    _audible = audible;
    [self describe];
}

- (void)setMuted:(BOOL)muted {
    _muted = muted;
    self.alpha = muted ? 0.45 : 1;
    [self describe];
}

- (void)moveTo:(float)value {
    [self setValue:value animated:NO];
    if (_changed) _changed(_value);
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    CGFloat y = [pan locationInView:self].y;
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            _dragging = YES;
            _lastY = y;
            _grabX = y;
            if (_grabbed) _grabbed(self);
            break;
        case UIGestureRecognizerStateChanged: {
            CGFloat travel = MAX(1, _travelBottom - _travelTop);
            CGFloat delta = (_lastY - y) / travel;
            _lastY = y;
            [self moveTo:_value + delta];
            break;
        }
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled:
            _dragging = NO;
            if (_grabbed) _grabbed(self);
            break;
        default:
            break;
    }
}

- (void)doubleTapped {
    [self moveTo:1];
}

- (void)stepBy:(float)step {
    [self moveTo:_value + step];
}

- (void)accessibilityIncrement {
    [self stepBy:0.05];
}

- (void)accessibilityDecrement {
    [self stepBy:-0.05];
}

- (BOOL)accessibilityActivate {
    [self setMuted:!_muted];
    return YES;
}

- (void)describe {
    NSString *word = _muted ? @"muted" : [NSString stringWithFormat:@"%.0f percent", _value * 100];
    self.accessibilityValue = [NSString stringWithFormat:@"%@, %.1f dB", word, _db];
}

- (BOOL)showLED:(NSInteger)index state:(NSInteger)state force:(BOOL)force {
    if (index < 0 || index >= _ledCount) return NO;
    if (!force && _ledState[index] == state) return NO;
    _ledState[index] = state;
    _leds[index].opacity = state ? 1 : 0.15;
    return YES;
}

- (BOOL)meterPeak:(float)peak live:(BOOL)live dt:(double)dt now:(double)now {
    NSInteger lit = lround(MAX(0, MIN(1, peak)) * _ledCount);
    BOOL changed = NO;
    if (lit > _hold) {
        _hold = lit;
        _holdAt = now;
    } else if (now - _holdAt > 0.6 && !live) {
        _hold = MAX(0, _hold - (NSInteger)MAX(1, dt * 12));
    }
    for (NSInteger index = 0; index < _ledCount; index++) {
        changed |= [self showLED:index state:index < _hold force:NO];
    }
    _lastTick = now;
    return changed;
}

- (BOOL)meterWave:(float)level {
    NSInteger lit = lround(MAX(0, MIN(1, level)) * _ledCount);
    BOOL changed = NO;
    for (NSInteger index = 0; index < _ledCount; index++) changed |= [self showLED:index state:index < lit force:NO];
    return changed;
}

- (void)meterOff {
    _hold = 0;
    for (NSInteger index = 0; index < _ledCount; index++) [self showLED:index state:0 force:YES];
}

@end

#pragma mark - the keys

@implementation SGRMixerKey {
    UIImageView *_image;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _reach = UIEdgeInsetsZero;
    _image = [[UIImageView alloc] initWithFrame:CGRectZero];
    _image.contentMode = UIViewContentModeScaleAspectFit;
    _image.userInteractionEnabled = NO;
    [self addSubview:_image];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _image.frame = self.bounds;
}

- (void)redraw {
    UIImage *image = self.imageFor ? self.imageFor(self) : nil;
    _image.image = [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    _image.tintColor = _lit ? SGRAccent() : SGRSecondary();
}

- (void)setLit:(BOOL)lit {
    _lit = lit;
    [self redraw];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    _image.alpha = highlighted ? 0.5 : 1;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    UIEdgeInsets reach = _reach;
    CGRect room = CGRectMake(CGRectGetMinX(self.bounds) - reach.left, CGRectGetMinY(self.bounds) - reach.top,
                             CGRectGetWidth(self.bounds) + reach.left + reach.right,
                             CGRectGetHeight(self.bounds) + reach.top + reach.bottom);
    return CGRectContainsPoint(room, point);
}

@end

@implementation SGRMixerPan
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}
@end

@implementation SGRMixerLinkTarget
- (void)tick:(CADisplayLink *)link {
    UIView *owner = self.owner;
    if ([owner respondsToSelector:@selector(tick:)]) [(id<SGRMixerTickable>)owner tick:link];
}
@end

#pragma mark - the words

@implementation SGRMixerText

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _names = @[@"Vocals", @"Instrumental"];
    _caption = @"Stem mixer";
    _subcaption = @"Vocals, and the instrumental they leave";
    _wellTitle = @"Stems";
    _wellBody = @"Instrumental only at the bottom, the original in the middle, vocals only at the top";
    _wellSize = @"Two faders: the vocals, and the original they leave";
    _wellStems = @"Bass, drums and other need a separator Spour does not have";
    _mute = @"Mute";
    _solo = @"Solo";
    _reset = @"Reset";
    return self;
}

@end

#pragma mark - the mixer body

@interface SGRMixerBody : UIView
@property (nonatomic, copy) void (^onLayout)(void);
@end

@implementation SGRMixerBody
- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.onLayout) self.onLayout();
}
@end

@interface SGRPlayerMixerContent ()
@property (nonatomic, strong) SGRMixerBody *mixer;
@end

@implementation SGRPlayerMixerContent {
    UILabel *_caption, *_subcaption, *_valueLabel, *_note;
    SGRMixerFader *_vocal, *_instrumental;
    SGRMixerKey *_mute, *_solo, *_reset;
    SGRMixerText *_text;
    UIEdgeInsets _band;
    BOOL _open, _mirroring;
    NSUInteger _closings;
    float _beforeMute;
}

@synthesize mixer = _mixer;

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _text = [SGRMixerText new];
    _mixer = [[SGRMixerBody alloc] initWithFrame:CGRectZero];
    _mixer.backgroundColor = UIColor.clearColor;
    _mixer.accessibilityLabel = _text.caption;

    _caption = [UILabel new];
    _caption.text = _text.caption;
    _caption.font = SGRFont(UIFontTextStyleTitle3, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge);
    _caption.textColor = SGRPrimary();
    [_mixer addSubview:_caption];

    _subcaption = [UILabel new];
    _subcaption.text = _text.subcaption;
    _subcaption.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryExtraLarge);
    _subcaption.textColor = SGRSecondary();
    _subcaption.numberOfLines = 2;
    [_mixer addSubview:_subcaption];

    _vocal = [[SGRMixerFader alloc] initWithFrame:CGRectZero];
    _vocal.name = _text.names.firstObject ?: @"Vocals";
    _vocal.value = MAX(0, MIN(1, SGSingVocalLevel()));
    __weak SGRPlayerMixerContent *weakSelf = self;
    _vocal.changed = ^(float value) { [weakSelf vocalChanged:value]; };
    _vocal.grabbed = ^(SGRMixerFader *fader) { [weakSelf refreshKeys]; };
    [_vocal setAccent:SGRAccent()];
    [_mixer addSubview:_vocal];

    _instrumental = [[SGRMixerFader alloc] initWithFrame:CGRectZero];
    _instrumental.name = _text.names.count > 1 ? _text.names[1] : @"Instrumental";
    _instrumental.value = 1 - _vocal.value;
    _instrumental.changed = ^(float value) { [weakSelf instrumentalChanged:value]; };
    _instrumental.grabbed = ^(SGRMixerFader *fader) { [weakSelf refreshKeys]; };
    [_instrumental setAccent:SGRAccent()];
    [_mixer addSubview:_instrumental];

    _valueLabel = [UILabel new];
    _valueLabel.font = SGRMonospacedDigitsFont(SGRFont(UIFontTextStyleCaption1, UIFontWeightMedium, UIContentSizeCategoryExtraLarge));
    _valueLabel.textColor = SGRSecondary();
    _valueLabel.textAlignment = NSTextAlignmentCenter;
    [_mixer addSubview:_valueLabel];

    _mute = [self key:_text.mute symbol:@"speaker.slash.fill" action:@selector(muteTapped)];
    _solo = [self key:_text.solo symbol:@"person.wave.2.fill" action:@selector(soloTapped)];
    _reset = [self key:_text.reset symbol:@"arrow.counterclockwise" action:@selector(resetTapped)];
    [_mixer addSubview:_mute];
    [_mixer addSubview:_solo];
    [_mixer addSubview:_reset];
    _solo.accessibilityLabel = @"Solo instrumental";

    _note = [UILabel new];
    _note.text = _text.wellStems;
    _note.font = SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryExtraLarge);
    _note.textColor = SGRTertiary();
    _note.numberOfLines = 2;
    _note.textAlignment = NSTextAlignmentCenter;
    [_mixer addSubview:_note];

    _mixer.onLayout = ^{ [weakSelf layoutMixer]; };
    [self refreshKeys];
    [self showValue];
    return self;
}

- (SGRMixerKey *)key:(NSString *)title symbol:(NSString *)symbol action:(SEL)action {
    SGRMixerKey *key = [[SGRMixerKey alloc] initWithFrame:CGRectZero];
    key.reach = UIEdgeInsetsMake(8, 8, 8, 8);
    key.imageFor = ^UIImage *(SGRMixerKey *k) { return [UIImage systemImageNamed:symbol]; };
    [key addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    key.accessibilityLabel = title;
    [key redraw];
    return key;
}

- (UIView *)view {
    return _mixer;
}

- (void)layoutMixer {
    CGRect bounds = _mixer.bounds;
    CGFloat side = SGRSideMargin;
    CGFloat width = CGRectGetWidth(bounds) - 2 * side;
    _caption.frame = CGRectMake(side, _band.top + 12, width, 26);
    _subcaption.frame = CGRectMake(side, CGRectGetMaxY(_caption.frame) + 2, width, 32);
    CGFloat keySide = 46, keyGap = 10;
    CGFloat keysTop = CGRectGetHeight(bounds) - _band.bottom - keySide - 34;
    CGFloat keysWidth = 3 * keySide + 2 * keyGap;
    CGFloat keysX = round((CGRectGetWidth(bounds) - keysWidth) / 2);
    _mute.frame = CGRectMake(keysX, keysTop, keySide, keySide);
    _solo.frame = CGRectMake(keysX + keySide + keyGap, keysTop, keySide, keySide);
    _reset.frame = CGRectMake(keysX + 2 * (keySide + keyGap), keysTop, keySide, keySide);
    _note.frame = CGRectMake(side, CGRectGetMaxY(_mute.frame) + 4, width, 26);
    CGFloat faderTop = CGRectGetMaxY(_subcaption.frame) + 8;
    CGFloat faderBottom = keysTop - 26;
    CGFloat faderHeight = MAX(60, faderBottom - faderTop);
    _vocal.frame = CGRectMake(round(CGRectGetMidX(bounds) - 76), faderTop, 72, faderHeight);
    _instrumental.frame = CGRectMake(round(CGRectGetMidX(bounds) + 4), faderTop, 72, faderHeight);
    _valueLabel.frame = CGRectMake(side, CGRectGetMaxY(_vocal.frame), width, 16);
}

- (void)setBand:(UIEdgeInsets)band duration:(NSTimeInterval)duration {
    _band = band;
    void (^layout)(void) = ^{ [self->_mixer setNeedsLayout]; [self->_mixer layoutIfNeeded]; };
    if (duration > 0) [UIView animateWithDuration:duration animations:layout]; else layout();
}

- (void)setControlsAway:(BOOL)away {
    _caption.hidden = away;
    _subcaption.hidden = away;
}

- (BOOL)holdsControls {
    return NO;
}

- (BOOL)hidesWhenIdle {
    return NO;
}

- (void)setPaused:(BOOL)paused {
    if (paused) {
        [_vocal meterOff];
        [_instrumental meterOff];
    } else {
        [_vocal setValue:_vocal.value animated:NO];
        [_instrumental setValue:_instrumental.value animated:NO];
    }
}

- (void)stageWillClose {
    _open = NO;
    _closings++;
    [_vocal describe];
    [_instrumental describe];
}

- (void)vocalChanged:(float)value {
    SGSingSetVocalLevel(value);
    if (!_mirroring) {
        _mirroring = YES;
        [_instrumental setValue:1 - value animated:YES];
        _mirroring = NO;
    }
    [self showValue];
}

- (void)instrumentalChanged:(float)value {
    if (_mirroring) return;
    float vocal = 1 - value;
    _mirroring = YES;
    [_vocal setValue:vocal animated:YES];
    _mirroring = NO;
    SGSingSetVocalLevel(vocal);
    [self showValue];
}

- (void)showValue {
    _valueLabel.text = [NSString stringWithFormat:@"%@ %.0f%% · %@ %.0f%%",
                        _vocal.name, _vocal.value * 100, _instrumental.name, _instrumental.value * 100];
}

- (void)refreshKeys {
    _mute.lit = _vocal.muted;
    _reset.lit = NO;
}

- (void)muteTapped {
    if (_vocal.muted) {
        [_vocal setMuted:NO];
        [_vocal moveTo:_beforeMute > 0 ? _beforeMute : 1];
    } else {
        _beforeMute = _vocal.value;
        [_vocal moveTo:0];
        [_vocal setMuted:YES];
    }
    _solo.lit = NO;
    [self refreshKeys];
    [self showValue];
}

- (void)soloTapped {
    // With two stems, soloing is silencing the other one: the instrumental alone, then back.
    if (!_solo.lit) {
        _beforeMute = _vocal.value;
        [_vocal setMuted:YES];
        [_vocal moveTo:0];
        _solo.lit = YES;
    } else {
        [_vocal setMuted:NO];
        [_vocal moveTo:_beforeMute > 0 ? _beforeMute : 1];
        _solo.lit = NO;
    }
    [self refreshKeys];
    [self showValue];
}

- (void)resetTapped {
    [_vocal setMuted:NO];
    [_vocal moveTo:1];
    _solo.lit = NO;
    [self refreshKeys];
    [self showValue];
}

@end
