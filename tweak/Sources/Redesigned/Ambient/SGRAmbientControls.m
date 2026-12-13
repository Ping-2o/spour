#import "Redesigned/Ambient/SGRAmbientControls.h"
#import "Redesigned/Kit/SGRKit.h"

#pragma mark - slider

@implementation SGRAmbientSlider {
    float _value;
    float _startValue;
    CGFloat _startX;
    BOOL _dragging;
    CALayer *_track;
    CALayer *_fill;
    CALayer *_thumb;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    _track = [CALayer layer];
    _track.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.18].CGColor;
    _fill = [CALayer layer];
    _fill.backgroundColor = SGRAccent().CGColor;
    _thumb = [CALayer layer];
    _thumb.backgroundColor = SGRPrimary().CGColor;
    _thumb.shadowColor = UIColor.blackColor.CGColor;
    _thumb.shadowOpacity = 0.35f;
    _thumb.shadowRadius = 6;
    _thumb.shadowOffset = CGSizeMake(0, 2);
    for (CALayer *layer in @[_track, _fill, _thumb]) [self.layer addSublayer:layer];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    [self addGestureRecognizer:pan];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    return self;
}

- (float)value { return _value; }
- (BOOL)isDragging { return _dragging; }

- (void)setValue:(float)value {
    float clamped = MAX(0, MIN(1, value));
    if (clamped == _value) return;
    _value = clamped;
    self.accessibilityValue = [NSString stringWithFormat:@"%d percent", (int)lroundf(clamped * 100)];
    [self setNeedsLayout];
    if (self.onChange) self.onChange(clamped);
}

- (void)setDragging:(BOOL)dragging {
    _dragging = dragging;
    [self setNeedsLayout];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if ([gesture isKindOfClass:UIPanGestureRecognizer.class]) {
        CGPoint velocity = [(UIPanGestureRecognizer *)gesture velocityInView:self];
        return fabs(velocity.x) >= fabs(velocity.y);
    }
    return YES;
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    CGPoint point = [pan locationInView:self];
    switch (pan.state) {
        case UIGestureRecognizerStateBegan:
            _startValue = _value;
            _startX = point.x;
            self.dragging = YES;
            break;
        case UIGestureRecognizerStateChanged: {
            CGFloat width = MAX(1, self.bounds.size.width);
            self.value = _startValue + (float)((point.x - _startX) / width);
            break;
        }
        default:
            self.dragging = NO;
            break;
    }
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    CGFloat width = MAX(1, self.bounds.size.width);
    self.value = (float)([tap locationInView:self].x / width);
}

- (void)accessibilityIncrement { self.value = _value + 0.05f; }
- (void)accessibilityDecrement { self.value = _value - 0.05f; }

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    CGFloat trackHeight = 4;
    _track.frame = CGRectMake(0, (height - trackHeight) / 2, width, trackHeight);
    _track.cornerRadius = trackHeight / 2;
    CGFloat filled = width * _value;
    _fill.frame = CGRectMake(0, (height - trackHeight) / 2, filled, trackHeight);
    _fill.cornerRadius = trackHeight / 2;
    CGFloat thumb = _dragging ? 26 : 20;
    _thumb.frame = CGRectMake(filled - thumb / 2, (height - thumb) / 2, thumb, thumb);
    _thumb.cornerRadius = thumb / 2;
    [CATransaction commit];
}

@end

#pragma mark - segments

@implementation SGRAmbientSegments {
    UIView *_glass;
    NSMutableArray<UILabel *> *_labels;
    NSInteger _picked;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _labels = [NSMutableArray array];
    _glass = [UIView new];
    _glass.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.16];
    _glass.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_glass];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    return self;
}

- (void)setItems:(NSArray<NSString *> *)items {
    for (UILabel *label in _labels) [label removeFromSuperview];
    [_labels removeAllObjects];
    _items = [items copy];
    for (NSString *item in items) {
        UILabel *label = [UILabel new];
        label.text = item;
        label.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryExtraExtraLarge);
        label.textAlignment = NSTextAlignmentCenter;
        label.textColor = SGRSecondary();
        [self addSubview:label];
        [_labels addObject:label];
    }
    [self setPicked:_picked];
    [self setNeedsLayout];
}

- (NSInteger)picked { return _picked; }
- (void)setPicked:(NSInteger)picked { [self setPicked:picked animated:NO]; }

- (void)setPicked:(NSInteger)picked animated:(BOOL)animated {
    if (!_labels.count) return;
    _picked = MIN(MAX(0, picked), (NSInteger)_labels.count - 1);
    for (NSInteger i = 0; i < (NSInteger)_labels.count; i++) _labels[i].textColor = i == _picked ? SGRPrimary() : SGRSecondary();
    self.accessibilityValue = _labels[_picked].text;
    if (animated) [UIView animateWithDuration:0.25 animations:^{ [self placePill]; }];
    else [self placePill];
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    if (!_labels.count) return;
    CGFloat width = self.bounds.size.width / _labels.count;
    NSInteger index = MIN((NSInteger)_labels.count - 1, MAX(0, (NSInteger)([tap locationInView:self].x / MAX(1, width))));
    [self setPicked:index animated:YES];
    if (self.onPick) self.onPick(index);
}

- (void)accessibilityIncrement { [self setPicked:_picked + 1 animated:YES]; if (self.onPick) self.onPick(_picked); }
- (void)accessibilityDecrement { [self setPicked:_picked - 1 animated:YES]; if (self.onPick) self.onPick(_picked); }

- (void)placePill {
    if (!_labels.count) return;
    CGFloat width = self.bounds.size.width / _labels.count;
    _glass.frame = CGRectInset(CGRectMake(width * _picked, 0, width, self.bounds.size.height), 2, 2);
    _glass.layer.cornerRadius = _glass.bounds.size.height / 2;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width / MAX(1, _labels.count);
    for (NSInteger i = 0; i < (NSInteger)_labels.count; i++) _labels[i].frame = CGRectMake(width * i, 0, width, self.bounds.size.height);
    [self placePill];
}

@end

#pragma mark - round

@implementation SGRAmbientRound {
    CGFloat _side;
    BOOL _lit;
    UIImageView *_glyph;
    UILabel *_caption;
    UIView *_disc;
}

- (instancetype)initWithSide:(CGFloat)side symbol:(NSString *)symbol size:(CGFloat)size caption:(NSString *)caption {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, side, side + 18)])) return nil;
    _side = side;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = caption;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    _disc = SGRGlassInside(self, "SGRAmbientRound", side);
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightMedium]]];
    _glyph.tintColor = SGRPrimary();
    _glyph.contentMode = UIViewContentModeCenter;
    [self addSubview:_glyph];
    _caption = [UILabel new];
    _caption.text = caption;
    _caption.font = SGRFont(UIFontTextStyleCaption2, UIFontWeightMedium, UIContentSizeCategoryLarge);
    _caption.textColor = SGRSecondary();
    _caption.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_caption];
    [self addTarget:self action:@selector(up) forControlEvents:UIControlEventTouchUpInside];
    [self addTarget:self action:@selector(down) forControlEvents:UIControlEventTouchDown];
    return self;
}

- (UIImageView *)glyph { return _glyph; }
- (NSString *)caption { return _caption.text; }
- (UIView *)disc { return _disc; }
- (BOOL)lit { return _lit; }

- (void)setLit:(BOOL)lit {
    _lit = lit;
    _glyph.tintColor = lit ? SGRAccent() : SGRPrimary();
    _disc.backgroundColor = lit ? [SGRAccent() colorWithAlphaComponent:0.22] : nil;
}

- (void)setSymbol:(NSString *)symbol {
    _glyph.image = [UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightMedium]];
}

- (void)down { self.alpha = 0.65; }
- (void)up { self.alpha = 1; if (self.onTap) self.onTap(); }

- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(_side, _side + 18); }

- (void)layoutSubviews {
    [super layoutSubviews];
    _disc.frame = CGRectMake((self.bounds.size.width - _side) / 2, 0, _side, _side);
    _disc.layer.cornerRadius = _side / 2;
    _glyph.frame = _disc.frame;
    _caption.frame = CGRectMake(-8, _side + 2, self.bounds.size.width + 16, 14);
}

@end

#pragma mark - side switch

@implementation SGRAmbientSideSwitch {
    UIView *_lit;
    UIImageView *_music;
    UIImageView *_ambient;
    NSInteger _side;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.10];
    self.layer.cornerRadius = 18;
    _lit = [UIView new];
    _lit.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.18];
    _lit.layer.cornerRadius = 15;
    [self addSubview:_lit];
    _ambient = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"waveform"]];
    _music = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note"]];
    _ambient.tintColor = SGRPrimary();
    _music.tintColor = SGRSecondary();
    _ambient.contentMode = UIViewContentModeCenter;
    _music.contentMode = UIViewContentModeCenter;
    [self addSubview:_ambient];
    [self addSubview:_music];
    [self addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (NSInteger)side { return _side; }

- (void)setSide:(NSInteger)side {
    _side = side ? 1 : 0;
    [self refresh];
}

- (void)tapped:(id)sender {
    self.side = 1 - _side;
    if (self.picked) self.picked(_side);
}

- (void)refresh {
    _ambient.tintColor = _side == 0 ? SGRPrimary() : SGRSecondary();
    _music.tintColor = _side == 1 ? SGRPrimary() : SGRSecondary();
    self.accessibilityValue = _side ? @"Music" : @"Ambient";
    [self setNeedsLayout];
}

- (void)layoutLit {
    CGFloat half = self.bounds.size.width / 2;
    _lit.frame = CGRectInset(CGRectMake(_side ? half : 0, 0, half, self.bounds.size.height), 3, 3);
    _lit.layer.cornerRadius = _lit.bounds.size.height / 2;
}

- (CGSize)sizeThatFits:(CGSize)size { return CGSizeMake(76, 36); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat half = self.bounds.size.width / 2;
    _ambient.frame = CGRectMake(0, 0, half, self.bounds.size.height);
    _music.frame = CGRectMake(half, 0, half, self.bounds.size.height);
    [self layoutLit];
}

@end

#pragma mark - chip

@implementation SGRAmbientChip {
    UILabel *_nameLabel;
    UIView *_fillView;
    NSInteger _index;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _fillView = [UIView new];
    _fillView.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.10];
    _fillView.layer.cornerRadius = 15;
    _fillView.userInteractionEnabled = NO;
    [self addSubview:_fillView];
    _nameLabel = [UILabel new];
    _nameLabel.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightMedium, UIContentSizeCategoryLarge);
    _nameLabel.textColor = SGRPrimary();
    _nameLabel.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_nameLabel];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (NSString *)name { return _nameLabel.text; }
- (void)setName:(NSString *)name { _nameLabel.text = name; self.accessibilityLabel = name; [self setNeedsLayout]; }
- (UIView *)fill { return _fillView; }
- (void)setFill:(UIView *)fill { _fillView = fill; }
- (NSInteger)index { return _index; }
- (void)setIndex:(NSInteger)index { _index = index; }

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    [self setNeedsLayout];
}

- (void)tapped { if (self.onTap) self.onTap(); }

- (CGSize)sizeThatFits:(CGSize)size {
    CGFloat width = [_nameLabel sizeThatFits:CGSizeMake(size.width, 20)].width + 24;
    return CGSizeMake(MAX(52, width), 30);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _fillView.frame = self.bounds;
    _fillView.layer.cornerRadius = self.bounds.size.height / 2;
    _nameLabel.frame = self.bounds;
}

@end
