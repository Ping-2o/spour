#import "ShaderTouches.h"
#import <QuartzCore/QuartzCore.h>

// The binary returns an opaque 48-byte struct from place:size: and speed:size:; the mod's own shader
// takes a CGPoint, so these return one and document the change.

@implementation SGShaderTouches {
    SGShaderTouch _slots[4];
    uint32_t _ids;
    BOOL _evented, _watching;
    float _since, _down, _streak;
    CGPoint _tap;
    double _tapAt;
    uint32_t _pinchA, _pinchB;
    double _pinchBase;
    uint32_t _taps, _downs, _ups, _newTaps, _newDowns, _newUps;
    int32_t _tapElement, _downElement;
    SGShaderTouchCounts _counts;
    double _lastTouch, _lastDown;
}

- (instancetype)initWithView:(UIView *)view {
    if (!(self = [super init])) return nil;
    _area = view;
    [self reset];
    return self;
}

- (void)dealloc {
    _touched = nil;
    _elementAt = nil;
}

- (void)reset {
    memset(_slots, 0, sizeof(_slots));
    for (int index = 0; index < 4; index++) { _slots[index].element = -1; _slots[index].phase = 2; }
    _ids = 0;
    _evented = NO;
    _since = _down = _streak = 0;
    _tap = CGPointZero;
    _tapAt = 0;
    _pinchA = _pinchB = 0;
    _pinchBase = 0;
    _taps = _downs = _ups = _newTaps = _newDowns = _newUps = 0;
    _tapElement = _downElement = -1;
    _counts = (SGShaderTouchCounts){0};
    _lastTouch = _lastDown = 0;
}

- (BOOL)watching { return _watching; }
- (double)lastTouch { return _lastTouch; }
- (double)lastDown { return _lastDown; }

- (void)setWatching:(BOOL)watching {
    _watching = watching;
    if (!watching) [self reset];
}

- (SGShaderTouch *)slotOfKey:(uint64_t)key {
    for (int index = 0; index < 4; index++) if (_slots[index].touch == key && _slots[index].phase < 2) return &_slots[index];
    return NULL;
}

- (SGShaderTouch *)freeSlot {
    for (int index = 0; index < 4; index++) if (_slots[index].phase >= 2) return &_slots[index];
    return NULL;
}

- (BOOL)apply:(int32_t)phase key:(uint64_t)key point:(CGPoint)point now:(double)now mayBegin:(BOOL)mayBegin {
    if (!_watching) return NO;
    SGShaderTouch *slot = [self slotOfKey:key];
    if (!slot && phase == 0 && mayBegin) slot = [self freeSlot];
    if (!slot) return NO;
    if (slot->touch != key) {
        slot->touch = key;
        slot->ID = ++_ids;
        slot->down = point;
        slot->downAt = now;
        slot->element = _elementAt ? _elementAt(point) : -1;
        _downs++;
        _newDowns++;
        _downElement = slot->element;
        _lastDown = now;
    }
    CGPoint last = slot->point;
    slot->last = last;
    slot->point = point;
    slot->lastAt = now;
    slot->phase = phase;
    slot->moved = phase == 1 || (phase == 0 && !CGPointEqualToPoint(point, slot->down));
    if (now > slot->downAt) {
        double dt = now - slot->downAt;
        slot->velocity = CGPointMake((point.x - slot->down.x) / dt, (point.y - slot->down.y) / dt);
    }
    if (phase == 2 || phase == 3) {
        slot->upAt = now;
        _ups++;
        _newUps++;
        // A press that ended where it began, quickly, is a tap.
        if (phase == 2 && now - slot->downAt < 0.35 && hypot(point.x - slot->down.x, point.y - slot->down.y) < 12) {
            _taps++;
            _newTaps++;
            _tap = point;
            _tapAt = now;
            _tapElement = slot->element;
        }
        _streak++;
    }
    _lastTouch = now;
    [self evented:now];
    if (_touched) _touched(self);
    return YES;
}

- (void)evented:(double)now {
    _since = (float)(now - _tapAt);
    _down = (float)(now - _lastDown);
    _evented = YES;
}

- (void)take:(id)recognizer {
    if (![recognizer respondsToSelector:@selector(state)]) return;
    NSInteger state = [recognizer state];
    if (![recognizer respondsToSelector:@selector(locationInView:)]) return;
    UIView *view = [recognizer respondsToSelector:@selector(view)] ? [recognizer view] : _area;
    CGPoint point = [recognizer locationInView:view];
    double now = CACurrentMediaTime();
    uint64_t key = (uint64_t)(uintptr_t)recognizer;
    switch (state) {
        case UIGestureRecognizerStateBegan: [self apply:0 key:key point:point now:now mayBegin:YES]; break;
        case UIGestureRecognizerStateChanged: [self apply:1 key:key point:point now:now mayBegin:NO]; break;
        case UIGestureRecognizerStateEnded: [self apply:2 key:key point:point now:now mayBegin:NO]; break;
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed: [self apply:3 key:key point:point now:now mayBegin:NO]; break;
        default: break;
    }
}

- (void)injectID:(uint64_t)identifier point:(CGPoint)point phase:(int32_t)phase {
    [self apply:phase key:identifier point:point now:CACurrentMediaTime() mayBegin:YES];
}

- (void)counts:(SGShaderTouchCounts *)counts {
    _counts.tapCount = (float)_taps;
    _counts.downCount = (float)_downs;
    _counts.upCount = (float)_ups;
    _counts.tapElement = _tapElement;
    _counts.newTaps = (float)_newTaps;
    _counts.newDowns = (float)_newDowns;
    _counts.newUps = (float)_newUps;
    _counts.downElement = _downElement;
    if (counts) *counts = _counts;
}

// Marks the counts as read: the next frame's "new" ones start from zero.
- (void)handed {
    _newTaps = _newDowns = _newUps = 0;
}

- (BOOL)heldInside:(CGRect)rect {
    for (int index = 0; index < 4; index++) {
        if (_slots[index].phase >= 2) continue;
        if (CGRectContainsPoint(rect, _slots[index].point)) return YES;
    }
    return NO;
}

- (CGPoint)place:(CGPoint)point size:(CGSize)size {
    if (!_uv || size.width <= 0 || size.height <= 0) return point;
    return CGPointMake(point.x / size.width, point.y / size.height);
}

- (CGPoint)speed:(CGPoint)speed size:(CGSize)size {
    if (!_uv || size.width <= 0 || size.height <= 0) return speed;
    return CGPointMake(speed.x / size.width, speed.y / size.height);
}

- (void)step:(double)dt into:(SGShaderTouchUniforms *)uniforms {
    if (!uniforms) return;
    memset(uniforms, 0, sizeof(*uniforms));
    CGSize size = _area ? _area.bounds.size : CGSizeZero;
    for (int index = 0; index < 4; index++) {
        SGShaderTouch *slot = &_slots[index];
        if (slot->phase >= 2 && slot->upAt > 0) continue;
        CGPoint point = [self place:slot->point size:size];
        CGPoint speed = [self speed:slot->velocity size:size];
        uniforms->slots[index][0] = (float)point.x;
        uniforms->slots[index][1] = (float)point.y;
        uniforms->slots[index][2] = (float)speed.x;
        uniforms->slots[index][3] = (float)speed.y;
    }
    SGShaderTouchCounts counts;
    [self counts:&counts];
    uniforms->tap = counts.tapCount;
    uniforms->down = counts.downCount;
    uniforms->up = counts.upCount;
    // Pinch is the distance between the first two fingers, over the one they started at.
    if (_slots[0].phase < 2 && _slots[1].phase < 2) {
        double span = hypot(_slots[0].point.x - _slots[1].point.x, _slots[0].point.y - _slots[1].point.y);
        if (!_pinchBase) _pinchBase = span > 0 ? span : 1;
        uniforms->pinch = (float)(span / _pinchBase);
    } else {
        _pinchBase = 0;
        uniforms->pinch = 1;
    }
    [self handed];
}
@end
