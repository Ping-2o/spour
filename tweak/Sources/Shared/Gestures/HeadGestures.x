// Head gestures: the watcher that reads AirPods head movement into double nods and head shakes and
// runs an action for each, the training it learns from, and the system haptics that play with it.
//
// The detection counts strokes against a threshold that rests with the head: a nod is two dips of
// pitch below where the head was, a shake is three swings of yaw from one side to the other. How far
// a stroke has to go comes from the sensitivity, and from what training learned about this pair of
// headphones (SGKeyHeadLearned holds the peak of each kind as a median). A gesture is only acted on
// while something plays, so a head moving to conversation does not skip songs.
#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"
#import "Headers/SPTPlayer.h"
#import <AudioToolbox/AudioToolbox.h>
#import <objc/message.h>
#import "HeadGestures.h"
#import "SGHeadMotion.h"

// How long a second stroke has to come within to be the same gesture.
static const NSTimeInterval kGestureWindow = 1.2;
// The thresholds before training, in radians (about 9 degrees).
static const double kNodRest = 0.16, kShakeRest = 0.22;
// A stroke is the share of the threshold the learned peak has to clear.
static const double kLearnedShare = 0.55;

#pragma mark - settings

NSArray<NSString *> *SGHeadActionNames(void) {
    return @[@"Like", @"Next song", @"Play or pause", @"Shuffle", @"Repeat"];
}

NSArray<NSString *> *SGHeadSensitivityNames(void) {
    return @[@"Low", @"Normal", @"High"];
}

static double sensitivityScale(void) {
    static const double scales[] = {1.25, 1, 0.75};
    NSInteger index = SGInt(SGKeyHeadSensitivity, 1);
    return scales[(NSUInteger)MAX(0, MIN(2, index))];
}

NSDictionary *SGHeadGesturesLearned(void) {
    NSDictionary *learned = [NSUserDefaults.standardUserDefaults dictionaryForKey:SGKeyHeadLearned];
    return [learned isKindOfClass:NSDictionary.class] ? learned : nil;
}

SGHeadAction SGHeadGestureAction(SGHeadGestureKind kind) {
    NSInteger fallback = kind == SGHeadGestureKindNod ? SGHeadActionLike : SGHeadActionSkip;
    NSInteger value = SGInt(kind == SGHeadGestureKindNod ? SGKeyHeadNod : SGKeyHeadShake, fallback);
    return value >= SGHeadActionLike && value <= SGHeadActionRepeat ? (SGHeadAction)value : (SGHeadAction)fallback;
}

static double thresholdFor(SGHeadGestureKind kind) {
    double learned = [SGHeadGesturesLearned()[kind == SGHeadGestureKindNod ? @"nod" : @"shake"] doubleValue];
    double rest = kind == SGHeadGestureKindNod ? kNodRest : kShakeRest;
    double base = learned > 0 ? learned * kLearnedShare : rest;
    return MAX(0.05, base * sensitivityScale());
}

#pragma mark - the watcher

NSNotificationName const SGHeadGestureDidHappenNotification = @"SGHeadGestureDidHappen";
NSNotificationName const SGHeadMotionDidChangeNotification = @"SGHeadMotionDidChange";
NSNotificationName const SGHeadLearningProgressNotification = @"SGHeadLearningProgress";

@interface SGHeadGestureWatcher () <CMHeadphoneMotionManagerDelegate, SGPlayerStateObserver>
- (void)setTrial:(BOOL)trial;
- (CMHeadphoneMotionManager *)manager;
- (BOOL)isAvailable;
- (void)noteMotionChange;
@end

@implementation SGHeadGestureWatcher {
    CMHeadphoneMotionManager *_manager;
    BOOL _listening;
    BOOL _connected;
    BOOL _trial;
    BOOL _playing;
    BOOL _baseSet;
    double _pitchBase, _yawBase;
    NSInteger _nodPhase;
    NSTimeInterval _lastNod;
    double _nodPeak;
    NSInteger _shakeSign;
    NSInteger _shakeCount;
    NSTimeInterval _lastShake;
    double _shakePeak;
    BOOL _learning;
    NSMutableArray<NSNumber *> *_nodSamples;
    NSMutableArray<NSNumber *> *_shakeSamples;
}

+ (instancetype)shared {
    static SGHeadGestureWatcher *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGHeadGestureWatcher new]; });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    SGAddPlayerStateObserver(self);
    return self;
}

- (BOOL)isListening { return _listening; }
- (BOOL)headphonesConnected { return _connected; }

- (CMHeadphoneMotionManager *)manager {
    if (_manager) return _manager;
    Class cls = NSClassFromString(@"CMHeadphoneMotionManager");
    if (!cls) return nil;
    _manager = [(CMHeadphoneMotionManager *)[cls alloc] init];
    _manager.delegate = self;
    return _manager;
}

- (BOOL)isAvailable {
    return [self manager].isDeviceMotionAvailable;
}

- (void)start {
    if (_listening) return;
    CMHeadphoneMotionManager *manager = [self manager];
    if (!manager || !manager.isDeviceMotionAvailable) {
        [self noteMotionChange];
        return;
    }
    _listening = YES;
    _baseSet = NO;
    _nodPhase = 0;
    _shakeSign = 0;
    _shakeCount = 0;
    __weak typeof(self) weakSelf = self;
    [manager startDeviceMotionUpdatesToQueue:NSOperationQueue.mainQueue withHandler:^(CMDeviceMotion *motion, NSError *error) {
        if (motion) [weakSelf handleMotion:motion];
    }];
    SGLog(@"head gestures: listening, motion available %@", manager.isDeviceMotionAvailable ? @"yes" : @"no");
    [self noteMotionChange];
}

- (void)stop {
    if (!_listening) return;
    _listening = NO;
    [_manager stopDeviceMotionUpdates];
    _baseSet = NO;
    SGLog(@"head gestures: stopped");
    [self noteMotionChange];
}

- (void)noteMotionChange {
    [NSNotificationCenter.defaultCenter postNotificationName:SGHeadMotionDidChangeNotification object:self];
}

- (void)handleMotion:(CMDeviceMotion *)motion {
    double pitch = motion.attitude.pitch, yaw = motion.attitude.yaw;
    if (!_baseSet) {
        _pitchBase = pitch;
        _yawBase = yaw;
        _baseSet = YES;
        return;
    }
    double dip = pitch - _pitchBase, swing = yaw - _yawBase;
    // The resting place follows only small, slow movement, so a nod is measured against where the
    // head sits and not against the nod itself.
    if (fabs(dip) < 0.05 && fabs(swing) < 0.05) {
        _pitchBase += dip * 0.05;
        _yawBase += swing * 0.05;
    }
    [self nodTo:dip];
    [self shakeTo:swing];
}

- (void)nodTo:(double)dip {
    double threshold = thresholdFor(SGHeadGestureKindNod);
    if (_nodPhase == 0) {
        if (dip < -threshold) {
            _nodPhase = 1;
            _nodPeak = fabs(dip);
        }
        return;
    }
    _nodPeak = MAX(_nodPeak, fabs(dip));
    // Back up near the resting place: one nod done.
    if (dip <= -threshold * 0.3) return;
    _nodPhase = 0;
    NSTimeInterval now = CACurrentMediaTime();
    if (now - _lastNod < kGestureWindow) {
        _lastNod = 0;
        [self recognized:SGHeadGestureKindNod amplitude:_nodPeak];
    } else {
        _lastNod = now;
    }
}

- (void)shakeTo:(double)swing {
    double threshold = thresholdFor(SGHeadGestureKindShake);
    NSInteger sign = swing > threshold ? 1 : (swing < -threshold ? -1 : 0);
    if (!sign) return;
    _shakePeak = MAX(_shakePeak, fabs(swing));
    if (sign == _shakeSign) return;
    _shakeSign = sign;
    NSTimeInterval now = CACurrentMediaTime();
    _shakeCount = now - _lastShake < kGestureWindow ? _shakeCount + 1 : 1;
    _lastShake = now;
    // Left, right, left: three swings across the head.
    if (_shakeCount < 3) return;
    _shakeCount = 0;
    _shakeSign = 0;
    [self recognized:SGHeadGestureKindShake amplitude:_shakePeak];
    _shakePeak = 0;
}

- (void)recognized:(SGHeadGestureKind)kind amplitude:(double)amplitude {
    if (_learning) {
        NSMutableArray<NSNumber *> *samples = kind == SGHeadGestureKindNod ? _nodSamples : _shakeSamples;
        [samples addObject:@(amplitude)];
        [NSNotificationCenter.defaultCenter postNotificationName:SGHeadLearningProgressNotification object:self
            userInfo:@{@"kind": @(kind), @"count": @(samples.count), @"amplitude": @(amplitude)}];
        return;
    }
    [NSNotificationCenter.defaultCenter postNotificationName:SGHeadGestureDidHappenNotification object:self
        userInfo:@{@"kind": @(kind)}];
    if (_trial || !_playing) return;
    [self perform:SGHeadGestureAction(kind)];
    if (SGEnabled(SGKeyHeadChime)) [self chime];
}

- (void)perform:(SGHeadAction)action {
    id<SPTPlayer> player = SGPlayer();
    if (!player) return;
    SPTPlayerState *state = player.state;
    switch (action) {
        case SGHeadActionLike:
            [self like];
            break;
        case SGHeadActionSkip:
            [player skipToNextTrackWithOptions:nil];
            break;
        case SGHeadActionPlayPause:
            if (state.isPaused) [player resume:nil];
            else [player pause:nil];
            break;
        case SGHeadActionShuffle:
            [player setShufflingContext:!state.options.shufflingContext];
            break;
        case SGHeadActionRepeat: {
            SPTPlayerOptions *options = [state.options copy];
            if (options.repeatingTrack) {
                options.repeatingTrack = NO;
                options.repeatingContext = NO;
            } else if (options.repeatingContext) {
                options.repeatingTrack = YES;
            } else {
                options.repeatingContext = YES;
            }
            [player setRepeatingContext:options.repeatingContext];
            if (options.repeatingTrack) [player setRepeatingTrack:YES];
            break;
        }
    }
}

// The like button has no player command we know of, so try Spotify's own object by common selectors
// (as the Live Activity and the mini player do).
- (void)like {
    id<SPTPlayer> player = SGPlayer();
    for (NSString *name in @[@"toggleLike", @"likeCurrentTrack", @"setLiked:"]) {
        SEL selector = NSSelectorFromString(name);
        if (![player respondsToSelector:selector]) continue;
        if ([name hasSuffix:@":"]) ((void (*)(id, SEL, BOOL))objc_msgSend)(player, selector, YES);
        else ((void (*)(id, SEL))objc_msgSend)(player, selector);
        return;
    }
    SGLog(@"head gestures: like: no like command on %@", player ? NSStringFromClass([player class]) : @"nil");
}

- (void)chime {
    if (SGSystemHapticsWatcher.mayChime) {
        AudioServicesPlaySystemSound(1057);
        [[UINotificationFeedbackGenerator new] notificationOccurred:UINotificationFeedbackTypeSuccess];
    } else {
        [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
    }
}

- (void)setTrial:(BOOL)trial { _trial = trial; }

- (void)beginLearning {
    _learning = YES;
    _nodSamples = [NSMutableArray array];
    _shakeSamples = [NSMutableArray array];
}

static double median(NSArray<NSNumber *> *values) {
    if (!values.count) return 0;
    NSArray<NSNumber *> *sorted = [values sortedArrayUsingSelector:@selector(compare:)];
    return sorted[sorted.count / 2].doubleValue;
}

- (NSDictionary *)endLearning {
    _learning = NO;
    NSMutableDictionary *learned = [SGHeadGesturesLearned() mutableCopy] ?: [NSMutableDictionary dictionary];
    double nod = median(_nodSamples), shake = median(_shakeSamples);
    if (nod > 0) learned[@"nod"] = @(nod);
    if (shake > 0) learned[@"shake"] = @(shake);
    if (learned.count) [NSUserDefaults.standardUserDefaults setObject:learned.copy forKey:SGKeyHeadLearned];
    _nodSamples = nil;
    _shakeSamples = nil;
    return learned.copy;
}

#pragma mark - what the app is doing

- (void)playerStateDidChange:(SPTPlayerState *)state {
    _playing = state.isPlaying && !state.isPaused;
}

- (void)headphoneMotionManagerDidConnect:(CMHeadphoneMotionManager *)manager {
    _connected = YES;
    SGLog(@"head gestures: headphones connected");
    [self noteMotionChange];
}

- (void)headphoneMotionManagerDidDisconnect:(CMHeadphoneMotionManager *)manager {
    _connected = NO;
    SGLog(@"head gestures: headphones disconnected");
    [self noteMotionChange];
    if (SGFlag(SGKeyHeadGestures, NO)) [self start];
}

@end

#pragma mark - what the settings ask for

BOOL SGHeadGesturesAvailable(void) {
    return [[SGHeadGestureWatcher shared] isAvailable];
}

BOOL SGHeadGesturesListening(void) {
    return [[SGHeadGestureWatcher shared] isListening];
}

NSString *SGHeadGesturesStatus(void) {
    if (!NSClassFromString(@"CMHeadphoneMotionManager")) return @"This iPhone can't read head movement.";
    SGHeadGestureWatcher *watcher = [SGHeadGestureWatcher shared];
    if (![watcher isAvailable]) {
        if (!watcher.headphonesConnected) return @"Connect your AirPods to this iPhone.";
        return @"No head movement from your headphones. Are both in your ears?";
    }
    NSDictionary *learned = SGHeadGesturesLearned();
    if (!learned.count) return @"Your headphones can read head movement. Nothing learned yet.";
    return @"Your headphones can read head movement, and your gestures are learned.";
}

void SGHeadGesturesSettingsChanged(void) {
    if (SGFlag(SGKeyHeadGestures, NO)) [[SGHeadGestureWatcher shared] start];
    else [[SGHeadGestureWatcher shared] stop];
}

void SGHeadGesturesSetTrial(BOOL trial) {
    [[SGHeadGestureWatcher shared] setTrial:trial];
}

void SGHeadGesturesBeginLearning(void) {
    [[SGHeadGestureWatcher shared] beginLearning];
}

NSDictionary *SGHeadGesturesEndLearning(void) {
    return [[SGHeadGestureWatcher shared] endLearning];
}

void SGHeadGesturesForgetLearned(void) {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:SGKeyHeadLearned];
}

#pragma mark - system haptics

@interface SGSystemHapticsWatcher () <SGPlayerStateObserver>
@end

@implementation SGSystemHapticsWatcher {
    BOOL _playing;
}

+ (instancetype)shared {
    static SGSystemHapticsWatcher *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGSystemHapticsWatcher new]; });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    SGAddPlayerStateObserver(self);
    return self;
}

- (BOOL)isPlaying { return _playing; }

// Reduce Motion is the one signal here that says the system would rather nothing buzzed.
+ (BOOL)mayChime {
    return !UIAccessibilityIsReduceMotionEnabled();
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    _playing = state.isPlaying && !state.isPaused;
}

@end

%ctor {
    [SGSystemHapticsWatcher shared];
    SGHeadGesturesSettingsChanged();
}
