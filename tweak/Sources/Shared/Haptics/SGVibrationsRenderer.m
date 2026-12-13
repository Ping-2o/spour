// Draws the stage's sprites with Core Animation layers: a ring is a bordered round layer, a dot a
// filled one, and the middle glows with the rumble. Layers are pooled and reused, never recreated a
// frame, so a card that runs for an hour does not grow.
#import "VibrationsScene.h"

@implementation SGVibrationsRenderer {
    NSMutableArray<CALayer *> *_rings;
    NSMutableArray<CALayer *> *_dots;
    CALayer *_glow;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _rings = [NSMutableArray array];
    _dots = [NSMutableArray array];
    _glow = [CALayer layer];
    _glow.backgroundColor = UIColor.clearColor.CGColor;
    return self;
}

- (CALayer *)layerIn:(NSMutableArray<CALayer *> *)pool at:(NSUInteger)index round:(BOOL)round in:(CALayer *)host {
    while (pool.count <= index) {
        CALayer *layer = [CALayer layer];
        if (round) layer.borderColor = UIColor.whiteColor.CGColor;
        else layer.backgroundColor = UIColor.whiteColor.CGColor;
        [host addSublayer:layer];
        [pool addObject:layer];
    }
    return pool[index];
}

- (void)render:(SGVibrationsStage *)stage accent:(UIColor *)accent inLayer:(CALayer *)host {
    if (!host) return;
    UIColor *colour = accent ?: UIColor.whiteColor;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];

    if (!_glow.superlayer) [host addSublayer:_glow];
    CGFloat side = MIN(host.bounds.size.width, host.bounds.size.height);
    CGFloat glow = side * (0.18f + 0.5f * stage.rumble);
    _glow.frame = CGRectMake((host.bounds.size.width - glow) / 2, (host.bounds.size.height - glow) / 2, glow, glow);
    _glow.cornerRadius = glow / 2;
    _glow.backgroundColor = [colour colorWithAlphaComponent:0.10f + 0.25f * stage.rumble + 0.3f * stage.flash].CGColor;

    NSUInteger ring = 0, dot = 0;
    for (NSValue *boxed in stage.sprites) {
        SGVibrationsSprite sprite;
        [boxed getValue:&sprite size:sizeof sprite];
        if (sprite.kind == SGVibrationsHitKindTap) {
            CALayer *layer = [self layerIn:_rings at:ring round:YES in:host];
            CGRect frame = CGRectMake(sprite.center.x - sprite.radius, sprite.center.y - sprite.radius,
                                      sprite.radius * 2, sprite.radius * 2);
            layer.frame = frame;
            layer.cornerRadius = sprite.radius;
            layer.borderWidth = MAX(0.5, sprite.width);
            layer.borderColor = [colour colorWithAlphaComponent:sprite.alpha].CGColor;
            layer.hidden = NO;
            ring++;
        } else {
            CALayer *layer = [self layerIn:_dots at:dot round:NO in:host];
            CGPoint at = CGPointMake(sprite.center.x + cos(sprite.turn) * sprite.radius,
                                     sprite.center.y + sin(sprite.turn) * sprite.radius);
            CGFloat dotSide = 4 + 3 * sprite.life;
            layer.frame = CGRectMake(at.x - dotSide / 2, at.y - dotSide / 2, dotSide, dotSide);
            layer.cornerRadius = dotSide / 2;
            layer.backgroundColor = [colour colorWithAlphaComponent:sprite.alpha].CGColor;
            layer.hidden = NO;
            dot++;
        }
    }
    for (NSUInteger i = ring; i < _rings.count; i++) _rings[i].hidden = YES;
    for (NSUInteger i = dot; i < _dots.count; i++) _dots[i].hidden = YES;

    [CATransaction commit];
}

- (void)reset {
    for (CALayer *layer in _rings) [layer removeFromSuperlayer];
    for (CALayer *layer in _dots) [layer removeFromSuperlayer];
    [_rings removeAllObjects];
    [_dots removeAllObjects];
    [_glow removeFromSuperlayer];
}

@end
