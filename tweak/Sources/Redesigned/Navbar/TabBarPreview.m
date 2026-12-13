// A still of the tab bar: see TabBarPreview.h. Ported from Chroma's SGRTabBarPreview; the
// dumps give its view tree, so the drawing here is the mod's own.
#import "Core/SGCore.h"
#import "TabBarPreview.h"
#import "Navbar.h"
#import "Redesigned/Kit/SGRGlass.h"
#import "Redesigned/Kit/SGRTokens.h"

static const CGFloat kPreviewHeight = 190;
static const CGFloat kBarHeight = 49;
static const NSInteger kPreviewItems = 5;

@implementation SGRTabBarPreview {
    NSArray<NSDictionary *> *_entries;
    BOOL _labels;
    BOOL _separate;
    BOOL _fadeOn;
    BOOL _inline;
    BOOL _device;
    UIView *_fade;
    CAGradientLayer *_fadeLayer;
    UIVisualEffectView *_barGlass;
    UIVisualEffectView *_circleGlass;
    UIView *_items;
    UIImageView *_circleGlyph;
    UIView *_card;
    UIView *_cardTrack;
    UIView *_cardProgress;
    UIVisualEffectView *_cardGlass;
    UIImageView *_cardArt;
    UIImageView *_cardDevice;
    UIImageView *_cardAdded;
    UIImageView *_cardPause;
    UILabel *_cardTitle;
    UILabel *_cardArtist;
    UIView *_mini;
    UIVisualEffectView *_miniGlass;
    UIImageView *_miniArt;
    NSMutableArray<UIButton *> *_miniButtons;
    UILabel *_miniTitle;
    UILabel *_miniArtist;
    NSArray *_shelf;
    UIView *_ring;
    unsigned long long _ringTurn;
    NSMutableArray<UIView *> *_itemViews;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:CGRectMake(frame.origin.x, frame.origin.y, frame.size.width, kPreviewHeight)])) return nil;
    self.clipsToBounds = NO;
    self.userInteractionEnabled = NO;
    _entries = @[];
    _labels = YES;
    _fadeOn = YES;
    _inline = YES;
    _itemViews = [NSMutableArray array];

    _fade = [UIView new];
    self.backgroundColor = UIColor.clearColor;
    [self addSubview:_fade];
    _fadeLayer = [CAGradientLayer layer];
    [_fade.layer addSublayer:_fadeLayer];
    NSMutableArray *colors = [NSMutableArray array], *locations = [NSMutableArray array];
    for (NSUInteger i = 0; i < 7; i++) {
        CGFloat t = (CGFloat)i / 6;
        [colors addObject:(id)[UIColor colorWithWhite:0 alpha:0.5 * t * t * (3 - 2 * t)].CGColor];
        [locations addObject:@(t)];
    }
    _fadeLayer.colors = colors;
    _fadeLayer.locations = locations;

    _barGlass = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
    [self addSubview:_barGlass];

    _items = [UIView new];
    [_barGlass.contentView addSubview:_items];

    _circleGlass = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
    [self addSubview:_circleGlass];
    _circleGlyph = [UIImageView new];
    _circleGlyph.image = [UIImage systemImageNamed:@"play.fill"];
    _circleGlyph.tintColor = SGRPrimary();
    _circleGlyph.contentMode = UIViewContentModeCenter;
    [_circleGlass.contentView addSubview:_circleGlyph];

    _card = [UIView new];
    [self addSubview:_card];
    _cardGlass = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
    [_card addSubview:_cardGlass];
    _cardArt = [self imageViewWithSymbol:@"music.note"];
    _cardDevice = [self imageViewWithSymbol:@"airpods"];
    _cardAdded = [self imageViewWithSymbol:@"plus.circle.fill"];
    _cardPause = [self imageViewWithSymbol:@"pause.fill"];
    _cardTrack = [UIView new];
    _cardTrack.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
    _cardProgress = [UIView new];
    _cardProgress.backgroundColor = SGRPrimary();
    [_cardTrack addSubview:_cardProgress];
    _cardTitle = [self labelWithSize:12 weight:UIFontWeightSemibold];
    _cardTitle.text = @"Song Title";
    _cardArtist = [self labelWithSize:10 weight:UIFontWeightRegular];
    _cardArtist.text = @"Artist";
    for (UIView *view in @[_cardArt, _cardDevice, _cardAdded, _cardPause, _cardTrack, _cardTitle, _cardArtist]) [_card addSubview:view];

    _mini = [UIView new];
    [_card addSubview:_mini];
    _miniGlass = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
    [_mini addSubview:_miniGlass];
    _miniArt = [self imageViewWithSymbol:@"music.note"];
    [_mini addSubview:_miniArt];
    _miniTitle = [self labelWithSize:10 weight:UIFontWeightSemibold];
    _miniTitle.text = @"Song";
    _miniArtist = [self labelWithSize:9 weight:UIFontWeightRegular];
    _miniArtist.text = @"Artist";
    [_mini addSubview:_miniTitle];
    [_mini addSubview:_miniArtist];
    _miniButtons = [NSMutableArray array];
    for (NSString *symbol in @[@"shuffle", @"backward.fill", @"play.fill", @"forward.fill", @"repeat"]) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
        button.tintColor = SGRPrimary();
        [_mini addSubview:button];
        [_miniButtons addObject:button];
    }

    _ring = [UIView new];
    _ring.layer.borderColor = SGRAccent().CGColor;
    _ring.layer.borderWidth = 1.5;
    _ring.layer.cornerRadius = 10;
    _ring.hidden = YES;
    [self addSubview:_ring];
    return self;
}

- (UIImageView *)imageViewWithSymbol:(NSString *)symbol {
    UIImageView *view = [UIImageView new];
    view.image = [UIImage systemImageNamed:symbol];
    view.tintColor = SGRSecondary();
    view.contentMode = UIViewContentModeCenter;
    return view;
}

- (UILabel *)labelWithSize:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = SGRPrimary();
    return label;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self setNeedsLayout];
}

- (void)showStill:(id)still {
}

- (BOOL)separateShown {
    return _separate;
}

- (void)showEntries:(NSArray<NSDictionary *> *)entries animated:(BOOL)animated {
    _entries = [entries copy] ?: @[];
    _separate = SGFlag(SGRKeyNavbarSeparateLast, NO);
    _labels = !SGFlag(SGRKeyNavbarHideLabels, YES);
    void (^change)(void) = ^{
        [self buildItems];
        [self place];
    };
    if (animated) [UIView animateWithDuration:0.25 animations:change]; else change();
}

- (void)buildItems {
    for (UIView *view in _itemViews) [view removeFromSuperview];
    [_itemViews removeAllObjects];
    NSUInteger count = MIN(_entries.count, (NSUInteger)kPreviewItems);
    for (NSUInteger i = 0; i < count; i++) {
        UIView *item = [UIView new];
        item.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
        item.layer.cornerRadius = 8;
        UILabel *label = [self labelWithSize:8 weight:UIFontWeightMedium];
        label.text = _entries[i][SGRNavbarTitle];
        label.textAlignment = NSTextAlignmentCenter;
        label.tag = 7;
        [item addSubview:label];
        [_items addSubview:item];
        [_itemViews addObject:item];
    }
    [self tintItems];
}

- (void)tintItems {
    for (NSUInteger i = 0; i < _itemViews.count; i++) {
        _itemViews[i].backgroundColor = i == 1 ? [SGRAccent() colorWithAlphaComponent:0.28] : [UIColor colorWithWhite:1 alpha:0.10];
    }
}

- (void)placeItems {
    CGFloat width = CGRectGetWidth(_items.bounds);
    NSUInteger count = _itemViews.count;
    if (!count) return;
    CGFloat slot = width / count;
    for (NSUInteger i = 0; i < count; i++) {
        CGRect frame = CGRectMake(i * slot + 4, 6, slot - 8, CGRectGetHeight(_items.bounds) - 12);
        if (_separate && i + 1 == count) frame.origin.x += 6;
        _itemViews[i].frame = frame;
        UILabel *label = [_itemViews[i] viewWithTag:7];
        label.frame = CGRectMake(0, CGRectGetHeight(frame) - 14, CGRectGetWidth(frame), 12);
        label.hidden = !_labels;
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self place];
}

- (void)place {
    CGFloat width = CGRectGetWidth(self.bounds), height = kPreviewHeight;
    CGFloat barTop = height - 14 - kBarHeight;
    _barGlass.frame = CGRectMake(12, barTop, width - 24, kBarHeight);
    _barGlass.layer.cornerRadius = kBarHeight / 2;
    _barGlass.clipsToBounds = YES;
    _items.frame = _barGlass.contentView.bounds;
    [self placeItems];

    _fade.frame = CGRectMake(0, 0, width, height);
    _fadeLayer.frame = _fade.bounds;
    _fade.hidden = !_fadeOn;

    _card.frame = CGRectMake(20, 12, width - 40, 96);
    _cardGlass.frame = _card.bounds;
    _card.layer.cornerRadius = 18;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.clipsToBounds = YES;
    _cardArt.frame = CGRectMake(10, 10, 44, 44);
    _cardArt.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    _cardArt.layer.cornerRadius = 8;
    _cardTitle.frame = CGRectMake(62, 12, CGRectGetWidth(_card.bounds) - 120, 16);
    _cardArtist.frame = CGRectMake(62, 28, CGRectGetWidth(_card.bounds) - 120, 14);
    _cardDevice.frame = CGRectMake(CGRectGetWidth(_card.bounds) - 70, 12, 20, 20);
    _cardAdded.frame = CGRectMake(CGRectGetWidth(_card.bounds) - 44, 12, 20, 20);
    _cardPause.frame = CGRectMake(CGRectGetWidth(_card.bounds) - 44, 42, 28, 28);
    _cardTrack.frame = CGRectMake(10, 62, CGRectGetWidth(_card.bounds) - 20, 3);
    _cardProgress.frame = CGRectMake(0, 0, CGRectGetWidth(_cardTrack.bounds) * 0.35, 3);

    _mini.frame = CGRectMake(20, height - 14 - kBarHeight - 58, width - 96, 50);
    _miniGlass.frame = _mini.bounds;
    _mini.layer.cornerRadius = 25;
    _mini.clipsToBounds = YES;
    _miniArt.frame = CGRectMake(8, 8, 34, 34);
    _miniTitle.frame = CGRectMake(50, 8, CGRectGetWidth(_mini.bounds) - 190, 14);
    _miniArtist.frame = CGRectMake(50, 23, CGRectGetWidth(_mini.bounds) - 190, 12);
    CGFloat buttonWidth = 26;
    for (NSUInteger i = 0; i < _miniButtons.count; i++) {
        _miniButtons[i].frame = CGRectMake(CGRectGetWidth(_mini.bounds) - 8 - (self->_miniButtons.count - i) * buttonWidth, 8, buttonWidth, 34);
    }

    _circleGlass.frame = CGRectMake(width - 54, barTop + 4, 40, 40);
    _circleGlass.layer.cornerRadius = 20;
    _circleGlass.clipsToBounds = YES;
    _circleGlyph.frame = _circleGlass.contentView.bounds;
    _ring.frame = [self rectOf:(NSInteger)_ringTurn];
}

- (CGRect)rectOf:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_itemViews.count) return CGRectZero;
    return [_itemViews[(NSUInteger)index] convertRect:_itemViews[(NSUInteger)index].bounds toView:self];
}

- (void)ringPart:(NSInteger)part {
    _ringTurn = (unsigned long long)MAX(0, part);
    _ring.hidden = _ringTurn >= _itemViews.count;
    [self setNeedsLayout];
}

@end
