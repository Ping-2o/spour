#import "SGTilePicker.h"
#import "SGPageStyle.h"

static const CGFloat kStripGap = 12, kStripSide = 16, kCaptionHeight = 16, kCaptionGap = 6;

@implementation SGTile
@end

@implementation SGTileButton

- (instancetype)initWithTile:(SGTile *)tile shape:(SGTileShape)shape {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _tile = tile;
    _shape = shape;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = tile.title;

    _holder = [UIView new];
    _holder.userInteractionEnabled = NO;
    _holder.clipsToBounds = YES;
    [self addSubview:_holder];

    _caption = [UILabel new];
    _caption.text = tile.title;
    _caption.font = SGSubtitleFont();
    _caption.textColor = SGGrey();
    _caption.textAlignment = NSTextAlignmentCenter;
    _caption.adjustsFontSizeToFitWidth = YES;
    _caption.minimumScaleFactor = 0.7;
    _caption.userInteractionEnabled = NO;
    [self addSubview:_caption];

    _ring = [CAShapeLayer layer];
    _ring.fillColor = UIColor.clearColor.CGColor;
    _ring.strokeColor = SGGreen().CGColor;
    _ring.lineWidth = 2;
    _ring.hidden = YES;
    [self.layer addSublayer:_ring];
    return self;
}

- (CGSize)intrinsicContentSize {
    CGFloat side = _shape == SGTileShapeWide ? 120 : 64;
    return CGSizeMake(side, side + kCaptionGap + kCaptionHeight);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height - kCaptionGap - kCaptionHeight;
    if (_shape == SGTileShapeWide) {
        _holder.frame = CGRectMake(0, 0, width, height);
        _holder.layer.cornerRadius = height / 2;
    } else {
        CGFloat side = MIN(width, height);
        _holder.frame = CGRectMake((width - side) / 2, 0, side, side);
        _holder.layer.cornerRadius = _shape == SGTileShapeCircle ? side / 2 : 14;
    }
    _caption.frame = CGRectMake(0, CGRectGetMaxY(_holder.frame) + kCaptionGap, width, kCaptionHeight);
    _ring.frame = _holder.frame;
    _ring.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(_holder.bounds, 1, 1) cornerRadius:_holder.layer.cornerRadius].CGPath;
    if (!CGSizeEqualToSize(_drawn, _holder.bounds.size)) {
        _drawn = _holder.bounds.size;
        [self drawArt:_drawn];
    }
}

// The tile's picture at the holder's size, or its colour, or a grey with a plus for the add tile.
- (void)drawArt:(CGSize)size {
    for (UIView *view in _holder.subviews) [view removeFromSuperview];
    _holder.backgroundColor = _tile.color ?: [UIColor colorWithWhite:1 alpha:0.12];
    if (_tile.art && size.width > 0) {
        UIView *art = _tile.art(size);
        if (art) {
            art.frame = (CGRect){CGPointZero, size};
            [_holder addSubview:art];
        }
    }
    if (!_tile.plus) return;
    UIImageView *plus = SGSymbolView(@"plus", 17, UIImageSymbolWeightSemibold, 17);
    plus.tintColor = UIColor.whiteColor;
    plus.center = CGPointMake(size.width / 2, size.height / 2);
    [_holder addSubview:plus];
}

- (void)setPicked:(BOOL)picked {
    if (_picked == picked) return;
    _picked = picked;
    _ring.hidden = !picked;
    _caption.textColor = picked ? UIColor.whiteColor : SGGrey();
    self.accessibilityTraits = UIAccessibilityTraitButton | (picked ? UIAccessibilityTraitSelected : 0);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.15 animations:^{
        self.transform = highlighted ? CGAffineTransformMakeScale(0.97, 0.97) : CGAffineTransformIdentity;
    }];
}

@end

@implementation SGTileStrip {
    NSArray<SGTileButton *> *_tiles;
    void (^_pick)(NSInteger index);
    NSInteger _current;
}

- (instancetype)initWithTiles:(NSArray<SGTile *> *)tiles shape:(SGTileShape)shape current:(NSInteger)current pick:(void (^)(NSInteger index))pick {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _shape = shape;
    _pick = [pick copy];
    _current = current;
    self.showsHorizontalScrollIndicator = NO;
    self.alwaysBounceHorizontal = YES;
    self.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentNever;
    NSMutableArray *buttons = [NSMutableArray arrayWithCapacity:tiles.count];
    [tiles enumerateObjectsUsingBlock:^(SGTile *tile, NSUInteger i, BOOL *stop) {
        SGTileButton *button = [[SGTileButton alloc] initWithTile:tile shape:shape];
        button.tag = (NSInteger)i;
        [button addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [buttons addObject:button];
        [self addSubview:button];
    }];
    _tiles = buttons;
    [self reloadAnimated:NO];
    return self;
}

- (NSArray<SGTileButton *> *)tiles { return _tiles; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = self.bounds.size.height, x = kStripSide;
    for (SGTileButton *button in _tiles) {
        CGSize size = button.intrinsicContentSize;
        button.frame = CGRectMake(x, 0, size.width, MIN(height, size.height));
        x = CGRectGetMaxX(button.frame) + kStripGap;
    }
    self.contentSize = CGSizeMake(x - kStripGap + kStripSide, height);
}

- (void)tapped:(SGTileButton *)sender {
    _current = sender.tag;
    [self reloadAnimated:YES];
    if (_pick) _pick(_current);
}

- (void)reload { [self reloadAnimated:NO]; }

- (void)reloadAnimated:(BOOL)animated {
    void (^apply)(void) = ^{
        [self->_tiles enumerateObjectsUsingBlock:^(SGTileButton *button, NSUInteger i, BOOL *stop) {
            button.picked = (NSInteger)i == self->_current;
        }];
    };
    if (animated) [UIView animateWithDuration:0.2 animations:apply];
    else apply();
    [self setNeedsLayout];
}

@end
