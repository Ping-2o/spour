// The preset strip (SGDSPPresetViews.h): tiles of presets, each a little picture of its curve, laid out in
// a sideways scroll. Drawn, not built from an image, so a preset's gains are all a tile needs.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "SGDSPPresetViews.h"

static const CGFloat kTileWidth = 92;
static const CGFloat kTileHeight = 96;
static const CGFloat kGap = 10;

#pragma mark - a tile

@implementation SGDSPPresetTile {
    NSString *_name;
    NSArray<NSNumber *> *_gains;
    UIImageView *_picture;
    UILabel *_caption;
    CAShapeLayer *_ring;
}

- (instancetype)initWithName:(NSString *)name gains:(NSArray<NSNumber *> *)gains {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, kTileWidth, kTileHeight)])) return nil;
    _name = [name copy];
    _gains = [gains copy] ?: @[];
    self.accessibilityLabel = name;
    self.accessibilityTraits = UIAccessibilityTraitButton;

    _picture = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, kTileWidth, kTileWidth)];
    _picture.contentMode = UIViewContentModeScaleAspectFit;
    _picture.userInteractionEnabled = NO;
    _picture.layer.cornerRadius = 14;
    _picture.layer.cornerCurve = kCACornerCurveContinuous;
    _picture.backgroundColor = SGCardBackground();
    _picture.clipsToBounds = YES;
    [self addSubview:_picture];

    _ring = [CAShapeLayer layer];
    _ring.fillColor = nil;
    _ring.lineWidth = 2;
    _ring.hidden = YES;
    [self.layer addSublayer:_ring];

    _caption = [UILabel new];
    _caption.font = SGSubtitleFont();
    _caption.textColor = SGGrey();
    _caption.textAlignment = NSTextAlignmentCenter;
    _caption.text = name;
    _caption.lineBreakMode = NSLineBreakByTruncatingTail;
    _caption.isAccessibilityElement = NO;
    [self addSubview:_caption];

    [self drawCurve];
    return self;
}

- (BOOL)picked {
    return !_ring.hidden;
}

- (void)setPicked:(BOOL)picked {
    _ring.hidden = !picked;
    _caption.textColor = picked ? UIColor.whiteColor : SGGrey();
    self.accessibilityTraits = picked ? UIAccessibilityTraitButton | UIAccessibilityTraitSelected : UIAccessibilityTraitButton;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.12 animations:^{ self.alpha = highlighted ? 0.6 : 1; }];
}

- (CGFloat)fittingWidth {
    return kTileWidth;
}

- (void)tintColorDidChange {
    [super tintColorDidChange];
    [self drawCurve];
}

// The curve over a flat middle line, filled under it, from -12 to 12 dB.
- (void)drawCurve {
    CGRect box = CGRectMake(6, 8, kTileWidth - 12, kTileWidth - 16);
    CGFloat mid = CGRectGetMidY(box);
    UIBezierPath *line = [UIBezierPath bezierPath], *area = [UIBezierPath bezierPath];
    NSInteger count = MAX((NSInteger)_gains.count, 2);
    for (NSInteger i = 0; i < count; i++) {
        double gain = i < (NSInteger)_gains.count ? _gains[(NSUInteger)i].doubleValue : 0;
        CGFloat x = CGRectGetMinX(box) + box.size.width * i / (count - 1);
        CGFloat y = mid - MAX(-12, MIN(12, gain)) / 12 * box.size.height / 2;
        CGPoint point = CGPointMake(x, y);
        if (i == 0) {
            [line moveToPoint:point];
            [area moveToPoint:CGPointMake(x, mid)];
        } else {
            [line addLineToPoint:point];
        }
        [area addLineToPoint:point];
        if (i == count - 1) [area addLineToPoint:CGPointMake(x, mid)];
    }
    [area closePath];
    UIColor *accent = SGGreen();
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(kTileWidth, kTileWidth)];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[accent colorWithAlphaComponent:0.16] setFill];
        [area fill];
        [accent setStroke];
        line.lineWidth = 1.6;
        line.lineJoinStyle = kCGLineJoinRound;
        [line stroke];
        [[UIColor colorWithWhite:1 alpha:0.14] setStroke];
        UIBezierPath *zero = [UIBezierPath bezierPath];
        [zero moveToPoint:CGPointMake(CGRectGetMinX(box), mid)];
        [zero addLineToPoint:CGPointMake(CGRectGetMaxX(box), mid)];
        zero.lineWidth = 1 / UIScreen.mainScreen.scale;
        [zero stroke];
    }];
    _picture.image = image;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _picture.frame = CGRectMake(0, 0, kTileWidth, kTileWidth);
    _caption.frame = CGRectMake(-4, kTileWidth + 6, kTileWidth + 8, 16);
    UIBezierPath *ring = [UIBezierPath bezierPathWithRoundedRect:_picture.frame cornerRadius:14];
    _ring.path = ring.CGPath;
    _ring.strokeColor = SGGreen().CGColor;
    _ring.frame = self.bounds;
}

@end

#pragma mark - the strip

@implementation SGDSPPresetStrip {
    NSArray<NSDictionary *> *_presets;
    NSMutableArray<SGDSPPresetTile *> *_tiles;
}

- (instancetype)initWithPresets:(NSArray<NSDictionary *> *)presets {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _presets = [presets copy] ?: @[];
    _tiles = [NSMutableArray array];
    self.showsHorizontalScrollIndicator = NO;
    self.alwaysBounceHorizontal = YES;
    self.contentInset = UIEdgeInsetsMake(0, 16, 0, 16);
    for (NSDictionary *preset in _presets) {
        SGDSPPresetTile *tile = [[SGDSPPresetTile alloc] initWithName:SGDSPPresetName(preset) gains:SGDSPPresetGains(preset)];
        tile.tag = (NSInteger)_tiles.count;
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:tile];
        [_tiles addObject:tile];
    }
    return self;
}

- (void)tapped:(SGDSPPresetTile *)tile {
    if (self.pick && tile.tag >= 0 && tile.tag < (NSInteger)_presets.count) self.pick(_presets[(NSUInteger)tile.tag]);
}

- (void)showMatch {
    NSDictionary *match = SGDSPMatchingPreset();
    NSString *identifier = SGDSPPresetID(match);
    for (NSUInteger i = 0; i < _tiles.count; i++) {
        [_tiles[i] setPicked:identifier.length && [SGDSPPresetID(_presets[i]) isEqualToString:identifier]];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat x = 0, height = self.bounds.size.height;
    for (SGDSPPresetTile *tile in _tiles) {
        CGFloat width = [tile fittingWidth];
        tile.frame = CGRectMake(x, (height - kTileHeight) / 2, width, kTileHeight);
        x += width + kGap;
    }
    self.contentSize = CGSizeMake(MAX(x - kGap, self.bounds.size.width - self.contentInset.left - self.contentInset.right), height);
}

@end

#pragma mark - the cell

@implementation SGDSPPresetsCell

- (void)layoutSubviews {
    [super layoutSubviews];
    self.strip.frame = self.contentView.bounds;
}

@end

#pragma mark - the screen

@implementation SGDSPScreenView {
    NSString *_key;
    NSData *_levels;
    BOOL _lit;
    NSString *_drawn;
    CGSize _size;
}

+ (NSDictionary<NSString *, UIImage *> *)images {
    static NSMutableDictionary<NSString *, UIImage *> *images;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ images = [NSMutableDictionary dictionary]; });
    return images;
}

- (NSString *)key {
    return _key;
}

- (BOOL)lit {
    return _lit;
}

- (void)show:(NSString *)key levels:(NSData *)levels {
    _key = [key copy];
    _levels = [levels copy];
    self.accessibilityLabel = key;
    [self draw];
}

- (void)setLit:(BOOL)lit {
    if (_lit == lit) return;
    _lit = lit;
    [self draw];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (CGSizeEqualToSize(_size, self.bounds.size)) return;
    _size = self.bounds.size;
    [self draw];
}

// A cheap fingerprint of the levels, so the cache key changes with them.
static NSUInteger levelsHash(NSData *data) {
    NSUInteger hash = data.length;
    const unsigned char *bytes = data.bytes;
    for (NSUInteger i = 0; i < data.length; i += 8) hash = hash * 31 + bytes[i];
    return hash;
}

- (void)draw {
    if (!_key.length || CGRectIsEmpty(self.bounds)) return;
    NSString *key = [NSString stringWithFormat:@"%@|%d|%lu|%lu", _key, _lit, (unsigned long)_levels.length, (unsigned long)levelsHash(_levels)];
    _drawn = key;
    UIImage *image = [SGDSPScreenView images][key];
    if (image) {
        self.image = image;
        return;
    }
    CGSize size = self.bounds.size;
    UIColor *accent = _lit ? SGGreen() : SGGrey();
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        UIBezierPath *plate = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0, 0, size.width, size.height) cornerRadius:14];
        [SGCardBackground() setFill];
        [plate fill];

        CGFloat side = 14, top = 16, bottom = size.height - 16;
        CGRect plot = CGRectMake(side, top, size.width - 2 * side, bottom - top);
        CGFloat mid = CGRectGetMidY(plot);
        UIBezierPath *grid = [UIBezierPath bezierPath];
        for (NSNumber *value in @[@12, @0, @-12]) {
            CGFloat y = mid - value.doubleValue / 12 * plot.size.height / 2;
            [grid moveToPoint:CGPointMake(CGRectGetMinX(plot), y)];
            [grid addLineToPoint:CGPointMake(CGRectGetMaxX(plot), y)];
        }
        [[UIColor colorWithWhite:1 alpha:0.08] setStroke];
        grid.lineWidth = 1 / UIScreen.mainScreen.scale;
        [grid stroke];

        NSUInteger count = _levels.length / sizeof(double);
        const double *levels = _levels.bytes;
        UIBezierPath *line = [UIBezierPath bezierPath], *area = [UIBezierPath bezierPath];
        for (NSUInteger i = 0; i < count; i++) {
            CGFloat x = count > 1 ? CGRectGetMinX(plot) + plot.size.width * i / (count - 1) : CGRectGetMinX(plot);
            CGFloat y = mid - MAX(-12, MIN(12, levels[i])) / 12 * plot.size.height / 2;
            CGPoint point = CGPointMake(x, y);
            if (i == 0) {
                [line moveToPoint:point];
                [area moveToPoint:CGPointMake(x, mid)];
            } else {
                [line addLineToPoint:point];
            }
            [area addLineToPoint:point];
            if (i == count - 1) [area addLineToPoint:CGPointMake(x, mid)];
        }
        [area closePath];
        [[accent colorWithAlphaComponent:0.16] setFill];
        [area fill];
        [accent setStroke];
        line.lineWidth = 1.6;
        line.lineJoinStyle = kCGLineJoinRound;
        [line stroke];
    }];
    ((NSMutableDictionary *)[SGDSPScreenView images])[key] = image;
    self.image = image;
}

@end
