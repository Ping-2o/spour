// The selected tab's lens: see BarSelection.h. The spring is stepped by a display link at the
// screen's rate, and the lens is a plain glass-coloured view the bar shapes.
#import "BarSelection.h"
#import "BarModel.h"
#import "Redesigned/Kit/SGRTokens.h"

// The spring's numbers, recovered from Chroma 1.3.0's SGRBarSelection
// (driveTo:damping:response: stores them and tick: integrates them):
//
//   omega = 2*pi/response,  acceleration = omega^2*(target-x) - 2*damping*omega*v
//
// integrated in one-millisecond steps. A tap or a release runs damping 0.85 over a 0.4 s
// response; a drag that follows the finger runs damping 0.86 over 0.15 s, so it keeps up.
// It settles once it is within 0.05 pt of its target and moving slower than 1 pt/s.
static const double kSGRTapDamping = 0.85;
static const double kSGRTapResponse = 0.4;
static const double kSGRDragDamping = 0.86;
static const double kSGRDragResponse = 0.15;
static const double kSGRSelectionRest = 0.05;
static const double kSGRSelectionStill = 1;
// Chroma's longest integrated step: a stalled frame never makes the spring explode.
static const double kSGRSelectionStep = 0.001;
static const double kSGRSelectionCatchUp = 0.5;

// Chroma's magnified lens is 1.16x, and its press swell is (width + extra)/width.
static const CGFloat kSGRLensMagnify = 1.16;

@interface SGRBarSelection ()
@property (nonatomic, readwrite) UIView *selectedRow;
@property (nonatomic, readwrite) UIView *stage;
@property (nonatomic, readwrite) UIView *lens;
@property (nonatomic, readwrite) BOOL busy;
@end

@implementation SGRBarSelection {
    UIView *_bar;
    UIView *_content;
    UIView *_tabRow;
    UIView *_pill;
    UIView *_plain;
    UIView *_veil;
    CADisplayLink *_link;
    CGRect _rest;
    CFTimeInterval _liftAt;
    CFTimeInterval _tickAt;
    BOOL _lifted;
    BOOL _falling;
    BOOL _unlifting;
    BOOL _driving;
    BOOL _yielded;
    BOOL _riding;
    BOOL _fading;
    double _x;
    double _vx;
    double _tx;
    double _damping;
    double _response;
    unsigned long long _moves;
    double _backdrop;
    BOOL _shown;
    BOOL _magnified;
}

+ (instancetype)selectionInBar:(UIView *)bar content:(UIView *)content tabRow:(UIView *)tabRow {
    SGRBarSelection *selection = [SGRBarSelection new];
    if (!selection) return nil;
    selection->_bar = bar;
    selection->_content = content;
    selection->_tabRow = tabRow;
    selection->_damping = kSGRTapDamping;
    selection->_response = kSGRTapResponse;
    [selection build];
    return selection;
}

- (void)build {
    _stage = [[UIView alloc] initWithFrame:CGRectZero];
    _stage.userInteractionEnabled = NO;
    _stage.clipsToBounds = YES;
    [_content addSubview:_stage];

    _pill = [[UIView alloc] initWithFrame:CGRectZero];
    _pill.userInteractionEnabled = NO;
    _pill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
    [_stage addSubview:_pill];

    _lens = [[UIView alloc] initWithFrame:CGRectZero];
    _lens.userInteractionEnabled = NO;
    _lens.backgroundColor = [UIColor colorWithWhite:1 alpha:0.22];
    [_stage addSubview:_lens];

    _plain = [[UIView alloc] initWithFrame:CGRectZero];
    _plain.userInteractionEnabled = NO;
    _plain.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    [_stage addSubview:_plain];

    _veil = [[UIView alloc] initWithFrame:CGRectZero];
    _veil.userInteractionEnabled = NO;
    _veil.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    [_stage insertSubview:_veil atIndex:0];
    [self setShown:NO];
}

- (void)dealloc {
    [_link invalidate];
}

#pragma mark - frames

- (void)setShown:(BOOL)shown {
    _shown = shown;
    _stage.hidden = !shown;
}

- (void)setBackdrop:(double)backdrop {
    _backdrop = backdrop;
    _veil.alpha = (CGFloat)MAX(0, MIN(1, backdrop));
}

- (void)veilTo:(CGSize)size {
    CGRect frame = _stage.frame;
    frame.size = size;
    _veil.frame = CGRectMake(0, 0, size.width, size.height);
    _stage.frame = frame;
}

- (void)lensSize:(CGSize)size center:(CGPoint)center {
    CGRect frame = CGRectMake(center.x - size.width / 2, center.y - size.height / 2, size.width, size.height);
    [self lensAt:frame];
}

- (void)lensSize:(CGSize)size {
    [self lensSize:size center:CGPointMake(CGRectGetMidX(_lens.frame), CGRectGetMidY(_lens.frame))];
}

- (void)lensAt:(CGRect)frame {
    _lens.frame = frame;
    _pill.frame = frame;
    _plain.frame = frame;
    _x = CGRectGetMidX(frame);
}

// Moves the lens, its pill and its plain backing to `x` without touching their size.
- (void)placeAtX:(double)x {
    CGRect frame = _lens.frame;
    frame.origin.x = (CGFloat)(x - frame.size.width / 2);
    _lens.frame = frame;
    _pill.frame = frame;
    _plain.frame = frame;
}

// Reduce Motion: no spring, the lens fades out at its old place and back in at the new one.
- (void)crossfadeTo:(CGRect)frame {
    if (_fading) {
        [self lensAt:frame];
        return;
    }
    _fading = YES;
    [UIView animateWithDuration:0.12 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_lens.alpha = 0;
        self->_pill.alpha = 0;
        self->_plain.alpha = 0;
    } completion:^(BOOL finished) {
        [self lensAt:frame];
        [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
            self->_lens.alpha = 1;
            self->_pill.alpha = 1;
            self->_plain.alpha = 1;
        } completion:^(BOOL done) {
            self->_fading = NO;
        }];
    }];
}

- (void)lensTo:(CGRect)frame {
    [self lensAt:frame];
    _rest = frame;
    _tx = CGRectGetMidX(frame);
}

- (void)restAt:(CGRect)frame {
    // Chroma springs from where the lens is, not from where it is going. Passing the target as
    // both ends was what made a tab change jump.
    [self restAt:frame from:_lens.frame];
}

- (void)restAt:(CGRect)frame from:(CGRect)from {
    _rest = frame;
    _tx = CGRectGetMidX(frame);
    // A finger is on the lens: the drag spring owns it until it is released.
    if (_lifted && !_unlifting) return;
    if (_stage.hidden || CGRectIsEmpty(_lens.frame)) {
        [self lensAt:frame];
        _vx = 0;
        return;
    }
    // Already there: laying the bar out again must not start a spring that has nothing to do.
    if (!_lifted && fabs(_x - _tx) < kSGRSelectionRest && fabs(_vx) < kSGRSelectionStill) {
        [self lensAt:frame];
        return;
    }
    if (SGRReduceMotion()) {
        [self crossfadeTo:frame];
        return;
    }
    // Keep the target's size (widths snap, Chroma springs only the centre) but leave the lens
    // where it is now, so the spring has somewhere to travel from.
    CGRect start = frame;
    start.origin.x = (CGFloat)(_x - start.size.width / 2);
    [self lensAt:start];
    [self driveTo:_tx damping:kSGRTapDamping response:kSGRTapResponse];
}

- (void)rideTo:(CGRect)frame {
    _riding = YES;
    _rest = frame;
    _tx = CGRectGetMidX(frame);
    [self driveTo:_tx damping:kSGRTapDamping response:kSGRTapResponse];
}

- (void)yield {
    _yielded = YES;
    _driving = NO;
    [_link invalidate];
    _link = nil;
    [self busyChanged];
}

#pragma mark - the spring

- (void)driveTo:(double)x damping:(double)damping response:(double)response {
    _tx = x;
    _damping = damping > 0 ? damping : kSGRTapDamping;
    _response = response > 0 ? response : kSGRTapResponse;
    if (SGRReduceMotion()) {
        _x = x;
        _vx = 0;
        [self placeAtX:x];
        _driving = NO;
        [self busyChanged];
        return;
    }
    _driving = YES;
    [self busyChanged];
    [self linkOn:YES];
}

- (void)linkOn:(BOOL)on {
    if (on) {
        if (_link) return;
        _tickAt = 0;
        _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
        [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    } else {
        [_link invalidate];
        _link = nil;
    }
}

- (void)tick:(CADisplayLink *)link {
    // Chroma reads targetTimestamp, the moment this frame is meant to show, not the last one.
    CFTimeInterval now = link.targetTimestamp;
    if (!_tickAt) {
        _tickAt = now;
        return;
    }
    double remaining = MIN(now - _tickAt, kSGRSelectionCatchUp);
    _tickAt = now;
    if (remaining <= 0) return;

    double omega = 2 * M_PI / _response;
    double pull = omega * omega;
    double drag = 2 * _damping * omega;
    while (remaining > 0) {
        double step = MIN(remaining, kSGRSelectionStep);
        double acceleration = pull * (_tx - _x) - drag * _vx;
        _vx += acceleration * step;
        _x += _vx * step;
        remaining -= step;
    }
    [self placeAtX:_x];

    if (fabs(_x - _tx) < kSGRSelectionRest && fabs(_vx) < kSGRSelectionStill) {
        _x = _tx;
        _vx = 0;
        [self tickRest];
        _driving = NO;
        [self linkOn:NO];
        [self busyChanged];
    }
}

#pragma mark - a press and a drag

- (void)magnify:(BOOL)magnify {
    _magnified = magnify;
    CGFloat scale = magnify ? kSGRLensMagnify : 1;
    CGAffineTransform transform = scale == 1 ? CGAffineTransformIdentity : CGAffineTransformMakeScale(scale, scale);
    if (SGRReduceMotion()) {
        _lens.transform = transform;
        return;
    }
    [UIView animateWithDuration:0.32 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_lens.transform = transform;
    } completion:nil];
}

- (void)pressAt:(CGRect)frame lifted:(BOOL)lifted jump:(BOOL)jump {
    _lifted = lifted;
    _liftAt = CACurrentMediaTime();
    _falling = NO;
    _unlifting = NO;
    _yielded = NO;
    if (jump) [self lensAt:frame]; else [self lensTo:frame];
    [self driveTo:CGRectGetMidX(frame) damping:kSGRTapDamping response:kSGRTapResponse];
    [self busyChanged];
}

- (void)followX:(double)x lo:(double)lo hi:(double)hi {
    if (!_lifted) return;
    _riding = YES;
    _moves++;
    [self driveTo:MAX(lo, MIN(x, hi)) damping:kSGRDragDamping response:kSGRDragResponse];
}

- (void)releaseTo:(CGRect)frame {
    _rest = frame;
    _riding = NO;
    [self driveTo:CGRectGetMidX(frame) damping:kSGRTapDamping response:kSGRTapResponse];
}

- (void)unliftTo:(CGRect)frame move:(unsigned long long)move {
    _unlifting = YES;
    _lifted = NO;
    _moves = move;
    [self releaseTo:frame];
    [self magnify:NO];
}

- (void)drop {
    _lifted = NO;
    _driving = NO;
    _riding = NO;
    _yielded = NO;
    [_link invalidate];
    _link = nil;
    _lens.transform = CGAffineTransformIdentity;
    [self busyChanged];
}

- (void)settled {
    _x = _tx;
    _vx = 0;
    [self tickRest];
}

- (void)tickRest {
    CGRect frame = _rest;
    if (!CGRectIsEmpty(_rest)) {
        frame.origin.x = (CGFloat)(_x - frame.size.width / 2);
    } else {
        frame = _lens.frame;
        frame.origin.x = (CGFloat)(_x - frame.size.width / 2);
    }
    _lens.frame = frame;
    _pill.frame = frame;
    _plain.frame = frame;
}

- (void)busyChanged {
    self.busy = _link != nil || _lifted;
}

- (BOOL)busy {
    return _link != nil || _lifted;
}

@end
