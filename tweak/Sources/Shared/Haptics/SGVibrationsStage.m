// The simulation behind the Vibrations preview: taps become rings that spread and fade, the bass
// level a rumble and a flash on each beat, and idle dots keep it alive between songs.
#import "VibrationsScene.h"

SGVibrationsLook SGVibrationsLookMake(CGFloat glow, CGFloat spread, CGFloat speed, CGFloat ringWidth, CGFloat dots, BOOL tinted) {
    SGVibrationsLook look;
    look.glow = glow;
    look.spread = spread;
    look.speed = speed;
    look.ringWidth = ringWidth;
    look.dots = dots;
    look.tinted = tinted;
    return look;
}

static const NSUInteger kMaxRings = 48;
// The level a beat has to cross, and the low point it has to have been under first.
static const float kBeatAbove = 0.16f, kBeatUnder = 0.1f;

@implementation SGVibrationsStage {
    NSMutableArray<NSValue *> *_sprites;
    CGSize _size;
    NSUInteger _hits;
    float _lastLevel;
    float _liveLevel;
    float _rumble;
    BOOL _beat;
    CGFloat _flash;
    CGFloat _sinceIdle;
    CGFloat _idleTurn;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _sprites = [NSMutableArray array];
    return self;
}

- (NSArray<NSValue *> *)sprites { return _sprites; }
- (CGFloat)flash { return _flash; }
- (float)rumble { return _rumble; }
- (BOOL)beat { return _beat; }
- (CGSize)size { return _size; }

- (void)resize:(CGSize)size {
    _size = size;
}

- (void)addSprite:(SGVibrationsSprite)sprite {
    if (_size.width < 1 || _size.height < 1) return;
    while (_sprites.count >= kMaxRings) [_sprites removeObjectAtIndex:0];
    [_sprites addObject:[NSValue valueWithBytes:&sprite objCType:@encode(SGVibrationsSprite)]];
}

- (void)spawnHit:(SGVibrationsHitKind)kind width:(CGFloat)width {
    CGFloat turn = ((CGFloat)arc4random_uniform(360) / 180.0) * M_PI;
    CGFloat jitter = MIN(_size.width, _size.height) * 0.18f * _rumble;
    SGVibrationsSprite sprite = {
        .center = CGPointMake(_size.width / 2 + cos(turn) * jitter, _size.height / 2 + sin(turn) * jitter),
        .radius = kind == SGVibrationsHitKindTap ? 10 : 6,
        .width = width,
        .life = 1,
        .turn = turn,
        .alpha = 1,
        .kind = kind,
    };
    [self addSprite:sprite];
}

- (void)tap {
    [self spawnHit:SGVibrationsHitKindTap width:3.5];
    _flash = 1;
}

- (void)step:(CFTimeInterval)step level:(float)level hits:(NSUInteger)hits look:(SGVibrationsLook)look accent:(UIColor *)accent reduceMotion:(BOOL)reduceMotion {
    CGFloat dt = (CGFloat)MAX(0, MIN(step, 0.1));
    if (dt <= 0 || _size.width < 1 || _size.height < 1) return;

    level = MAX(0, MIN(1, level));
    _liveLevel += (level - _liveLevel) * MIN(1, dt * 10);
    float rumbleTarget = _liveLevel > 0.05f ? MIN(1, (_liveLevel - 0.03f) * 1.4f) : 0;
    _rumble += (rumbleTarget - _rumble) * MIN(1, dt * 6);

    // A beat is the level coming up over the line after having been under it, so a steady loud
    // passage flashes once rather than every frame.
    _beat = level > kBeatAbove && _lastLevel <= kBeatUnder;
    _lastLevel = level;
    if (_beat && !reduceMotion) _flash = MIN(1, _flash + 0.45f);
    _flash = MAX(0, _flash - dt * (CGFloat)look.speed * 2.2f);

    NSUInteger born = hits > _hits ? hits - _hits : 0;
    _hits = hits;
    for (NSUInteger i = 0; i < MIN(born, (NSUInteger)4); i++) {
        [self spawnHit:SGVibrationsHitKindTap width:MAX(1, look.ringWidth)];
    }

    NSMutableArray<NSValue *> *alive = [NSMutableArray arrayWithCapacity:_sprites.count];
    for (NSValue *boxed in _sprites) {
        SGVibrationsSprite sprite;
        [boxed getValue:&sprite size:sizeof sprite];
        sprite.life -= dt * (CGFloat)look.speed * (sprite.kind == SGVibrationsHitKindTap ? 0.9f : 0.55f);
        if (sprite.life <= 0) continue;
        sprite.radius += dt * (CGFloat)look.spread * (sprite.kind == SGVibrationsHitKindTap ? 1 : 0.45f) * (1 + 0.6f * _rumble);
        sprite.turn += dt * 0.6f;
        sprite.alpha = MAX(0, sprite.life * sprite.life * (CGFloat)look.glow);
        [alive addObject:[NSValue valueWithBytes:&sprite objCType:@encode(SGVibrationsSprite)]];
    }
    _sprites = alive;

    // Idle dots, so the card is not dead between songs.
    _sinceIdle += dt;
    CGFloat every = look.dots > 0 ? 1.6f / (CGFloat)look.dots : 0;
    if (every > 0 && _sinceIdle >= every) {
        _sinceIdle = 0;
        _idleTurn += 2.4f;
        SGVibrationsSprite dot = {
            .center = CGPointMake(_size.width / 2, _size.height / 2),
            .radius = MIN(_size.width, _size.height) * 0.5f * 0.72f,
            .width = 2.5,
            .life = 1,
            .turn = _idleTurn,
            .alpha = 0.5,
            .kind = SGVibrationsHitKindRumble,
        };
        [self addSprite:dot];
    }
}

@end
