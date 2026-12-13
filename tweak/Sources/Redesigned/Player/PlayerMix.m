#import <AVFoundation/AVFoundation.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"
#import "PlayerMix.h"

BOOL SGRMixStageEnabled(void) {
    return SGEnabled(SGRKeyMixStage);
}

#pragma mark - a card

@interface SGRPlayerMixCard : UIView
@property (nonatomic, readonly) AVPlayer *player;
@property (nonatomic, readonly) BOOL hasPicture;
- (void)setPicture:(UIImage *)picture;
- (void)sharePlayer:(AVPlayer *)player;
- (void)playFile:(NSURL *)file;
- (BOOL)tickVideo;
- (void)placeAt:(CGRect)frame radius:(CGFloat)radius card:(CGFloat)card dim:(CGFloat)dim;
- (void)stop;
@end

@implementation SGRPlayerMixCard {
    CALayer *_shadow, *_face, *_pictureLayer, *_dim;
    AVPlayerLayer *_video;
    AVQueuePlayer *_own;
    AVPlayerLooper *_looper;
    float _videoShown;
    BOOL _hasPicture;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    _shadow = [CALayer layer];
    _shadow.shadowColor = UIColor.blackColor.CGColor;
    _shadow.shadowOpacity = 0.45;
    _shadow.shadowRadius = 14;
    _shadow.shadowOffset = CGSizeMake(0, 6);
    [self.layer addSublayer:_shadow];
    _face = [CALayer layer];
    _face.backgroundColor = UIColor.blackColor.CGColor;
    _face.masksToBounds = YES;
    [self.layer addSublayer:_face];
    _pictureLayer = [CALayer layer];
    _pictureLayer.contentsGravity = kCAGravityResizeAspectFill;
    _pictureLayer.masksToBounds = YES;
    [self.layer addSublayer:_pictureLayer];
    _dim = [CALayer layer];
    _dim.backgroundColor = UIColor.blackColor.CGColor;
    _dim.opacity = 0;
    [self.layer addSublayer:_dim];
    return self;
}

- (AVPlayer *)player {
    return _own;
}

- (BOOL)hasPicture {
    return _hasPicture;
}

- (void)setPicture:(UIImage *)picture {
    _hasPicture = picture != nil;
    _pictureLayer.contents = (__bridge id)picture.CGImage;
}

- (void)sharePlayer:(AVPlayer *)player {
    if (!_video) {
        _video = [AVPlayerLayer layer];
        _video.videoGravity = AVLayerVideoGravityResizeAspectFill;
        [self.layer addSublayer:_video];
    }
    _video.player = player;
}

- (void)playFile:(NSURL *)file {
    if (!file) return;
    _own = [AVQueuePlayer new];
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:file];
    _looper = [AVPlayerLooper playerLooperWithPlayer:_own templateItem:item];
    [self sharePlayer:_own];
    [_own play];
}

- (BOOL)tickVideo {
    if (!_video.player) return NO;
    float shown = _video.player.rate > 0 ? 1 : 0;
    if (shown == _videoShown) return NO;
    _videoShown = shown;
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.2];
    _video.opacity = shown;
    [CATransaction commit];
    return YES;
}

- (void)placeAt:(CGRect)frame radius:(CGFloat)radius card:(CGFloat)card dim:(CGFloat)dim {
    self.frame = frame;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _shadow.frame = self.bounds;
    _shadow.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:radius].CGPath;
    _face.frame = self.bounds;
    _face.cornerRadius = radius;
    _pictureLayer.frame = self.bounds;
    _pictureLayer.cornerRadius = radius;
    _dim.frame = self.bounds;
    _dim.cornerRadius = radius;
    _dim.opacity = dim;
    _video.frame = self.bounds;
    _video.cornerRadius = radius;
    [CATransaction commit];
    (void)card;
}

- (void)stop {
    [_own pause];
    _video.player = nil;
    [_looper disableLooping];
    _looper = nil;
    _own = nil;
}

- (void)dealloc {
    [self stop];
}

@end

#pragma mark - the stage

@interface SGRPlayerMixStage : UIView
@property (nonatomic, readonly) BOOL running;
- (BOOL)begin:(id)track start:(double)start length:(double)length;
- (void)showFrom:(UIImage *)from to:(UIImage *)to;
- (void)follow:(id)something;
- (CGRect)cardFrame;
- (void)washFrom:(UIColor *)from to:(UIColor *)to;
- (void)tick;
- (void)followTo;
- (void)reveal;
- (void)readTo:(CGRect)frame;
- (void)layoutAt:(double)t;
- (void)handOff;
- (void)end:(id)something animated:(BOOL)animated;
- (void)letSpotifyMixGo:(NSUInteger)sent checks:(NSUInteger)checks;
- (void)finish:(double)t wash:(BOOL)wash;
@end

@interface SGRPlayerMixTicker : NSObject
@property (nonatomic, weak) SGRPlayerMixStage *stage;
- (void)tick:(CADisplayLink *)link;
@end

@implementation SGRPlayerMixTicker
- (void)tick:(CADisplayLink *)link {
    [self.stage tick];
}
@end

@interface SGRPlayerMixWatcher : NSObject <SGPlayerStateObserver>
@end

@implementation SGRPlayerMixWatcher
- (void)playerStateDidChange:(SPTPlayerState *)state {
    [NSNotificationCenter.defaultCenter postNotificationName:@"spotifyglass.redesign.player.mixDidChange" object:nil];
}
- (void)playerUpNextDidChange:(id)change {
    [NSNotificationCenter.defaultCenter postNotificationName:@"spotifyglass.redesign.player.mixDidChange" object:nil];
}
@end

@implementation SGRPlayerMixStage {
    CALayer *_wash, *_scrim;
    CAGradientLayer *_washFrom, *_washTo;
    SGRPlayerMixCard *_from, *_to;
    CADisplayLink *_link;
    SGRPlayerMixTicker *_ticker;
    NSUInteger _watch, _run;
    BOOL _running, _shown, _switched, _washes, _toFrozen;
    double _mixStart, _total, _tau, _lastTau, _tauSwitch, _posSwitch, _rate, _stuckSince, _askedAt;
    NSString *_fromUID, *_toURI;
    SPTPlayerTrack *_toTrack;
    NSInteger _fromLook, _toLook;
    CGRect _fromFrame, _toFrame;
    double _fromRadius, _fromCard, _toRadius, _toCard;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    self.backgroundColor = UIColor.clearColor;
    _wash = [CALayer layer];
    _washFrom = [CAGradientLayer layer];
    _washTo = [CAGradientLayer layer];
    _scrim = [CALayer layer];
    _scrim.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.25].CGColor;
    for (CALayer *layer in @[_wash, _washFrom, _washTo, _scrim]) [self.layer addSublayer:layer];
    _from = [[SGRPlayerMixCard alloc] initWithFrame:CGRectZero];
    _to = [[SGRPlayerMixCard alloc] initWithFrame:CGRectZero];
    [self addSubview:_from];
    [self addSubview:_to];
    _fromCard = _toCard = 0;
    _fromRadius = _toRadius = 16;
    _total = 0.5;
    return self;
}

- (void)dealloc {
    [_link invalidate];
}

- (BOOL)running {
    return _running;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) [self end:nil animated:NO];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    for (CALayer *layer in @[_wash, _washFrom, _washTo, _scrim]) layer.frame = self.bounds;
    [CATransaction commit];
    if (!_running) [self layoutAt:_tau];
}

- (void)follow:(id)something {
    (void)something;
}

- (void)showFrom:(UIImage *)from to:(UIImage *)to {
    [_from setPicture:from];
    [_to setPicture:to];
    _fromFrame = self.bounds;
    _toFrame = self.bounds;
}

- (CGRect)cardFrame {
    return _to.frame;
}

- (BOOL)begin:(id)track start:(double)start length:(double)length {
    if (_running) return NO;
    _running = YES;
    _shown = YES;
    _total = MAX(0.2, length);
    _mixStart = CACurrentMediaTime() - MAX(0, start);
    _tau = 0;
    _run = ++_watch;
    if (!_ticker) _ticker = [SGRPlayerMixTicker new];
    _ticker.stage = self;
    [_link invalidate];
    _link = [CADisplayLink displayLinkWithTarget:_ticker selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 120);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    (void)track;
    return YES;
}

- (void)washFrom:(UIColor *)from to:(UIColor *)to {
    _washes = YES;
    _washFrom.colors = @[(id)(from ?: UIColor.blackColor).CGColor, (id)(from ?: UIColor.blackColor).CGColor];
    _washTo.colors = @[(id)(to ?: UIColor.blackColor).CGColor, (id)(to ?: UIColor.blackColor).CGColor];
    _washTo.opacity = 0;
}

- (void)tick {
    if (!_running) return;
    double now = CACurrentMediaTime();
    double tau = MAX(0, MIN(1, (now - _mixStart) / _total));
    _rate = (tau - _lastTau) / MAX(0.001, now - _askedAt);
    _lastTau = tau;
    _askedAt = now;
    _tau = tau;
    [self layoutAt:tau];
    [_from tickVideo];
    [_to tickVideo];
    if (tau >= 1) [self finish:1 wash:_washes];
}

- (void)layoutAt:(double)t {
    CGFloat eased = t * t * (3 - 2 * t);
    _to.alpha = eased;
    _from.alpha = 1 - eased * 0.6;
    CGRect bounds = self.bounds;
    CGFloat shrink = 1 - 0.12 * eased;
    CGRect from = CGRectMake(0, 0, CGRectGetWidth(bounds) * shrink, CGRectGetHeight(bounds) * shrink);
    from = CGRectOffset(from, (CGRectGetWidth(bounds) - CGRectGetWidth(from)) / 2, (CGRectGetHeight(bounds) - CGRectGetHeight(from)) / 2);
    [_from placeAt:from radius:_fromRadius + 8 * eased card:_fromCard dim:0.4 * eased];
    [_to placeAt:bounds radius:_toRadius card:_toCard dim:0];
    _to.transform = CGAffineTransformMakeScale(0.92 + 0.08 * eased, 0.92 + 0.08 * eased);
    if (_washes) {
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        _washTo.opacity = eased;
        [CATransaction commit];
    }
}

- (void)followTo {
    _toFrozen = NO;
    [self reveal];
}

- (void)reveal {
    _shown = YES;
    _to.hidden = NO;
}

- (void)readTo:(CGRect)frame {
    _toFrame = frame;
}

- (void)handOff {
    _switched = YES;
    _from.hidden = YES;
}

- (void)end:(id)something animated:(BOOL)animated {
    [self finish:_tau wash:animated];
    (void)something;
}

- (void)letSpotifyMixGo:(NSUInteger)sent checks:(NSUInteger)checks {
    (void)sent;
    (void)checks;
}

- (void)finish:(double)t wash:(BOOL)wash {
    if (!_running) return;
    _running = NO;
    [_link invalidate];
    _link = nil;
    void (^done)(BOOL) = ^(BOOL finished) {
        [self removeFromSuperview];
    };
    if (wash && !SGRReduceMotion()) [UIView animateWithDuration:0.2 animations:^{ self.alpha = 0; } completion:done];
    else done(YES);
    (void)t;
}

@end

#pragma mark - over a view

void SGRMixPlay(UIView *host, UIImage *fromImage, UIImage *toImage) {
    if (!host || !fromImage || !toImage || fromImage == toImage || !SGRMixStageEnabled() || SGRReduceMotion()) return;
    UIView *parent = host.superview;
    if (!parent) return;
    SGRPlayerMixStage *stage = [[SGRPlayerMixStage alloc] initWithFrame:host.frame];
    stage.autoresizingMask = host.autoresizingMask;
    [parent insertSubview:stage aboveSubview:host];
    [stage setNeedsLayout];
    [stage layoutIfNeeded];
    [stage showFrom:fromImage to:toImage];
    [stage begin:nil start:0 length:0.45];
}
