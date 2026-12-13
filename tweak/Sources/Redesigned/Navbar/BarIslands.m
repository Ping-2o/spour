// The glass under the bar's islands: see BarIslands.h. Ported from Chroma's SGRBarIslands; the
// two fixed C arrays of the dump are NSMutableArrays here, and the scene/morph structs are named.
#import "Core/SGCore.h"
#import "BarIslands.h"

@implementation SGRBarIslands {
    __weak UIView *_host;
    NSMutableArray<UIVisualEffectView *> *_glass;
    NSMutableArray<UIView *> *_box;
    UIVisualEffect *_effect;
    SGRBarIslandScene _scene;
    SGRBarIslandMorph _morph;
}

- (instancetype)initIn:(UIView *)host effect:(UIVisualEffect *)effect {
    if (!(self = [super init])) return nil;
    _host = host;
    _effect = effect ?: SGGlassEffect();
    _glass = [NSMutableArray array];
    _box = [NSMutableArray array];
    for (NSUInteger i = 0; i < SGRBarMaxIslands; i++) {
        UIView *box = [[UIView alloc] initWithFrame:CGRectZero];
        box.hidden = YES;
        box.userInteractionEnabled = NO;
        UIVisualEffectView *glass = [[UIVisualEffectView alloc] initWithEffect:_effect];
        glass.userInteractionEnabled = NO;
        glass.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [box addSubview:glass];
        [_box addObject:box];
        [_glass addObject:glass];
    }
    return self;
}

- (void)addBoxesTo:(UIView *)host {
    for (UIView *box in _box) if (box.superview != host) [host insertSubview:box atIndex:0];
    _host = host;
}

- (void)setEffect:(UIVisualEffect *)effect animated:(BOOL)animated {
    if (!effect || effect == _effect) return;
    _effect = effect;
    void (^change)(void) = ^{
        for (UIVisualEffectView *glass in self->_glass) glass.effect = effect;
    };
    if (animated) [UIView animateWithDuration:0.25 animations:change]; else change();
}

- (void)put:(NSInteger)piece at:(CGRect)frame {
    if (piece < 0 || piece >= SGRBarMaxIslands) return;
    UIView *box = _box[(NSUInteger)piece];
    box.hidden = NO;
    box.frame = frame;
    UIVisualEffectView *glass = _glass[(NSUInteger)piece];
    glass.frame = box.bounds;
    SGShapeGlass(glass, CGRectGetHeight(frame) / 2, NO);
    _scene.pieces[piece] = (typeof(_scene.pieces[0])){YES, NO, frame, _scene.pieces[piece].tabs};
}

- (const SGRBarIslandMorph *)applyPlan:(const SGRBarPlan *)plan islandTabs:(const unsigned int *)islandTabs travel:(BOOL)travel {
    memset(&_morph, 0, sizeof(_morph));
    for (NSUInteger i = 0; i < plan->islandCount; i++) {
        _morph.role[i] = (unsigned char)i;
        _morph.island[i] = (signed char)i;
        _morph.pieceOfIsland[i] = (signed char)i;
        _morph.from[i] = _scene.pieces[i].frame;
        _morph.to[i] = plan->islandFrames[i];
        _morph.hosted[i] = _scene.pieces[i].on;
        _morph.taken[i] = YES;
        [self put:(NSInteger)i at:plan->islandFrames[i]];
        _scene.pieces[i].tabs = islandTabs ? islandTabs[i] : 0;
    }
    for (NSUInteger i = plan->islandCount; i < SGRBarMaxIslands; i++) {
        if (_scene.pieces[i].on) [self vacate:(NSInteger)i];
    }
    if (plan->capsuleShown) {
        _scene.capsule = YES;
        _scene.capsuleInRow = plan->capsuleInRow;
        _scene.capsuleFrame = plan->capsule;
    }
    return &_morph;
}

- (void)vacate:(NSInteger)piece {
    if (piece < 0 || piece >= SGRBarMaxIslands) return;
    _scene.pieces[piece].on = NO;
    _scene.pieces[piece].leaving = YES;
    UIView *box = _box[(NSUInteger)piece];
    [UIView animateWithDuration:0.2 animations:^{
        box.alpha = 0;
    } completion:^(BOOL finished) {
        box.hidden = YES;
        box.alpha = 1;
    }];
}

- (void)settle {
    for (NSUInteger i = 0; i < SGRBarMaxIslands; i++) {
        _scene.pieces[i].leaving = NO;
        if (!_scene.pieces[i].on) _box[i].hidden = YES;
    }
}

- (UIView *)pieceOfIsland:(NSInteger)island {
    return island >= 0 && island < SGRBarMaxIslands ? _box[(NSUInteger)island] : nil;
}

- (UIView *)boxOfIsland:(NSInteger)island {
    return [self pieceOfIsland:island];
}

- (UIView *)boxOfPiece:(NSInteger)piece {
    return piece >= 0 && piece < SGRBarMaxIslands ? _box[(NSUInteger)piece] : nil;
}

- (NSInteger)shown:(id __unsafe_unretained *)pieces fading:(BOOL *)fading {
    NSInteger shown = 0;
    for (NSUInteger i = 0; i < SGRBarMaxIslands; i++) {
        if (pieces) pieces[i] = _scene.pieces[i].on ? _box[i] : nil;
        if (fading) fading[i] = _scene.pieces[i].leaving;
        if (_scene.pieces[i].on) shown++;
    }
    return shown;
}

@end
