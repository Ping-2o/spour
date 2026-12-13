// The selected tab's lens: see BarSelection.h. The spring is stepped by a display link at the
// screen's rate, and the lens is a plain glass-coloured view the bar shapes.
#import "BarSelection.h"
#import "BarModel.h"

// The lens settles once it is within a tenth of a point of its target and barely moving, so a
// display link is not left running on a still bar.
static const double kSGRSelectionRest = 0.1;
static const double kSGRSelectionStill = 0.5;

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
    selection->_damping = 1;
    selection->_response = 0.35;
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

- (void)lensTo:(CGRect)frame {
    [self lensAt:frame];
    _rest = frame;
    _tx = CGRectGetMidX(frame);
}

- (void)restAt:(CGRect)frame {
    [self restAt:frame from:frame];
}

- (void)restAt:(CGRect)frame from:(CGRect)from {
    _rest = frame;
    _tx = CGRectGetMidX(frame);
    // Already there: laying the bar out again must not start a spring that has nothing to do.
    if (!_lifted && fabs(_x - _tx) < kSGRSelectionRest && fabs(_vx) < kSGRSelectionStill) {
        [self lensAt:frame];
        return;
    }
    [self lensAt:from];
    [self driveTo:_tx damping:_damping response:_response];
}

- (void)rideTo:(CGRect)frame {
    _riding = YES;
    _rest = frame;
    _tx = CGRectGetMidX(frame);
    [self driveTo:_tx damping:_damping response:_response];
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
    _damping = damping > 0 ? damping : 1;
    _response = response > 0 ? response : 0.35;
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
    CFTimeInterval now = link.timestamp;
    if (!_tickAt) {
        _tickAt = now;
        return;
    }
    double dt = MIN(now - _tickAt, 1.0 / 30.0);
    _tickAt = now;
    double omega = 2 * M_PI / _response;
    double acceleration = -omega * omega * (_x - _tx) - 2 * _damping * omega * _vx;
    _vx += acceleration * dt;
    _x += _vx * dt;

    CGRect frame = _lens.frame;
    frame.origin.x = (CGFloat)(_x - frame.size.width / 2);
    _lens.frame = frame;
    _pill.frame = frame;
    _plain.frame = frame;

    if (fabs(_x - _tx) < kSGRSelectionRest && fabs(_vx) < kSGRSelectionStill) {
        _x = _tx;
        _vx = 0;
        frame.origin.x = (CGFloat)(_x - frame.size.width / 2);
        _lens.frame = frame;
        _pill.frame = frame;
        _plain.frame = frame;
        _driving = NO;
        [self linkOn:NO];
        [self busyChanged];
    }
}

#pragma mark - a press and a drag

- (void)magnify:(BOOL)magnify {
    _magnified = magnify;
    _lens.transform = magnify ? CGAffineTransformMakeScale(1.08, 1.08) : CGAffineTransformIdentity;
}

- (void)pressAt:(CGRect)frame lifted:(BOOL)lifted jump:(BOOL)jump {
    _lifted = lifted;
    _liftAt = CACurrentMediaTime();
    _falling = NO;
    _unlifting = NO;
    _yielded = NO;
    if (jump) [self lensAt:frame]; else [self lensTo:frame];
    [self driveTo:CGRectGetMidX(frame) damping:lifted ? 0.72 : 1 response:lifted ? 0.28 : 0.4];
    [self busyChanged];
}

- (void)followX:(double)x lo:(double)lo hi:(double)hi {
    if (!_lifted) return;
    _riding = YES;
    _tx = MAX(lo, MIN(x, hi));
    _x += (_tx - _x) * 0.5;
    _vx = 0;
    CGRect frame = _lens.frame;
    frame.origin.x = (CGFloat)(_x - frame.size.width / 2);
    _lens.frame = frame;
    _pill.frame = frame;
    _plain.frame = frame;
    _moves++;
}

- (void)releaseTo:(CGRect)frame {
    _rest = frame;
    _riding = NO;
    [self driveTo:CGRectGetMidX(frame) damping:0.86 response:0.34];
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
