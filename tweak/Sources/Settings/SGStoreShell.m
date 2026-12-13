#import "SGStoreShell.h"
#import "SGPageStyle.h"

@implementation SGStoreUnmaskedLayer

// Chroma passes every mask request through with NO: the shelf draws past its cell.
- (void)setMasksToBounds:(BOOL)masksToBounds {
    [super setMasksToBounds:NO];
}

@end

static const CGFloat kBadgeGlyphX = 10, kBadgeGlyphWidth = 14, kBadgeTextX = 29, kBadgeTextRoom = 11;

@implementation SGStoreGlassBadge

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.contentHorizontalAlignment = UIControlContentHorizontalAlignmentCenter;

    _glyph = [UIImageView new];
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.tintColor = UIColor.whiteColor;

    _word = [UILabel new];
    _word.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    _word.textColor = UIColor.whiteColor;

    [self addSubview:_glyph];
    [self addSubview:_word];
    self.accessibilityElements = @[_glyph, _word];
    return self;
}

// A word adds the glyph's slot and the gaps to either side; no word leaves the width as asked.
- (CGFloat)widthFor:(CGFloat)width {
    if (!_word.text.length) return width;
    return ceil([_word sizeThatFits:CGSizeMake(10000, width)].width + kBadgeTextX + kBadgeTextRoom);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    if (!_word.text.length) {
        _glyph.frame = bounds;
        _word.frame = CGRectZero;
        return;
    }
    _glyph.frame = CGRectMake(kBadgeGlyphX, 0, kBadgeGlyphWidth, bounds.size.height);
    _word.frame = CGRectMake(kBadgeTextX, 0, MAX(0, bounds.size.width - kBadgeTextX - kBadgeTextRoom), bounds.size.height);
}

@end

@implementation SGStoreMenuButton

- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willDisplayMenuForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:interaction willDisplayMenuForConfiguration:configuration animator:animator];
    if (_menuShown) _menuShown(YES);
}

// Closing, the owner hears about it with the menu's own animation, so a change it makes moves with
// the menu going away rather than snapping after it.
- (void)contextMenuInteraction:(UIContextMenuInteraction *)interaction willEndForConfiguration:(UIContextMenuConfiguration *)configuration animator:(id<UIContextMenuInteractionAnimating>)animator {
    [super contextMenuInteraction:interaction willEndForConfiguration:configuration animator:animator];
    void (^block)(BOOL) = _menuShown;
    if (!block) return;
    if (animator) [animator addAnimations:^{ block(NO); }];
    else block(NO);
}

@end

@implementation SGStoreTitleView {
    __weak UITableView *_table;
    BOOL _large;
}

- (instancetype)initWithTable:(UITableView *)table title:(NSString *)title large:(BOOL)large {
    CGFloat height = large ? 46 : 38;
    if (!(self = [super initWithFrame:CGRectMake(0, 0, table.bounds.size.width, height)])) return nil;
    _table = table;
    _large = large;

    _label = [UILabel new];
    if (large) {
        _label.text = title;
        _label.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
        _label.textColor = SGGreen();
    } else {
        _label.text = title.uppercaseString;
        _label.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        _label.textColor = SGGrey();
    }
    _label.accessibilityTraits = UIAccessibilityTraitHeader;
    [self addSubview:_label];
    return self;
}

// A trailing view or a second line takes the old one out first, then asks for a new layout.
- (void)setTrailing:(UIView *)trailing {
    if (_trailing == trailing) return;
    [_trailing removeFromSuperview];
    _trailing = trailing;
    if (trailing) [self addSubview:trailing];
    [self setNeedsLayout];
}

- (void)setBelow:(UIView *)below {
    if (_below == below) return;
    [_below removeFromSuperview];
    _below = below;
    if (below) [self addSubview:below];
    [self setNeedsLayout];
}

// A large title with a second line under it is as tall as that line plus its gap and the title.
- (CGFloat)height {
    if (!_large) return 38;
    if (_below) return _below.bounds.size.height + 10 + 46;
    return 46;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    UITableView *table = _table;
    CGFloat left = 16, right = 16;
    if (table) {
        left = MAX(table.layoutMargins.left - self.frame.origin.x, 0);
        right = MAX(CGRectGetMaxX(self.frame) - (table.bounds.size.width - table.layoutMargins.right), 0);
    }
    CGFloat width = MAX(self.bounds.size.width - left - right, 0);
    if (!_large) {
        _label.frame = CGRectMake(left, 0, width, 38);
        return;
    }
    CGFloat used = 0;
    if (_trailing) {
        CGSize fit = [_trailing sizeThatFits:CGSizeMake(width, 46)];
        CGFloat w = MIN(fit.width, width / 2);
        _trailing.frame = CGRectMake(left + width - w, (46 - fit.height) / 2, w, fit.height);
        used = w + 8;
    }
    _label.frame = CGRectMake(left, 0, MAX(width - used, 0), 46);
    if (_below) {
        CGSize fit = [_below sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)];
        _below.frame = CGRectMake(left, 46, width, fit.height);
    }
}

@end

// The five kinds the store lists, in the order the picker shows them.
static NSString *SGStoreKindName(NSInteger kind) {
    switch (kind) {
        case 0: return @"Shaders";
        case 1: return @"Lyrics";
        case 2: return @"Tab bar";
        case 3: return @"Lock screen";
        case 4: return @"Presets";
    }
    return @"";
}

// Counts read short next to a chip: 1.2k, 3.4m.
static NSString *SGStoreKindCount(NSInteger count) {
    if (count >= 1000000) return [NSString stringWithFormat:@"%.1fm", count / 1000000.0];
    if (count >= 1000) return [NSString stringWithFormat:@"%.1fk", count / 1000.0];
    return [NSString stringWithFormat:@"%ld", (long)count];
}

@implementation SGStoreKindChips {
    NSArray<NSNumber *> *_kinds;
    NSMutableArray<UIButton *> *_buttons;
    BOOL _pickedInView;
}

- (instancetype)initWithKinds:(NSArray<NSNumber *> *)kinds picked:(NSInteger)picked {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _kinds = [kinds copy];
    _picked = picked;
    _side = 16;
    _buttons = [NSMutableArray array];
    self.showsHorizontalScrollIndicator = NO;
    self.alwaysBounceHorizontal = YES;
    self.clipsToBounds = NO;
    for (NSNumber *kind in _kinds) {
        __weak SGStoreKindChips *weakSelf = self;
        NSInteger value = kind.integerValue;
        UIButtonConfiguration *configuration = [UIButtonConfiguration filledButtonConfiguration];
        UIButton *button = [UIButton buttonWithConfiguration:configuration primaryAction:[UIAction actionWithHandler:^(UIAction *action) {
            [weakSelf chipTapped:value];
        }]];
        [_buttons addObject:button];
        [self addSubview:button];
    }
    [self restyle];
    return self;
}

- (void)setPicked:(NSInteger)picked {
    _picked = picked;
    [self restyle];
}

- (void)setCounts:(NSDictionary<NSNumber *, NSNumber *> *)counts {
    _counts = [counts copy];
    [self restyle];
}

- (void)chipTapped:(NSInteger)kind {
    if (kind == _picked || !_tapped) return;
    _tapped(kind);
}

// Each chip is its name, and its count in smaller digits when there is one, in the accent colour
// when picked and the plain text colour otherwise; a picked chip also tells VoiceOver so.
- (void)restyle {
    [_buttons enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger index, BOOL *stop) {
        if (index >= self->_kinds.count) return;
        NSInteger kind = self->_kinds[index].integerValue;
        BOOL picked = kind == self->_picked;
        UIColor *tint = picked ? SGGreen() : UIColor.whiteColor;

        NSMutableAttributedString *title = [[NSMutableAttributedString alloc] initWithString:SGStoreKindName(kind) attributes:@{
            NSFontAttributeName: [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold],
            NSForegroundColorAttributeName: tint,
        }];
        NSNumber *count = self->_counts[@(kind)];
        if (count) {
            NSAttributedString *extra = [[NSAttributedString alloc] initWithString:[@"  " stringByAppendingString:SGStoreKindCount(count.integerValue)] attributes:@{
                NSFontAttributeName: [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightRegular],
                NSForegroundColorAttributeName: [tint colorWithAlphaComponent:0.6],
            }];
            [title appendAttributedString:extra];
        }

        UIButtonConfiguration *configuration = button.configuration;
        configuration.attributedTitle = title;
        configuration.baseBackgroundColor = picked ? SGGreen() : [UIColor colorWithWhite:1 alpha:0.1];
        configuration.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
        configuration.contentInsets = NSDirectionalEdgeInsetsMake(0, 15, 0, 15);
        button.configuration = configuration;
        button.accessibilityTraits = UIAccessibilityTraitButton | (picked ? UIAccessibilityTraitSelected : 0);
    }];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat x = _side, height = self.bounds.size.height;
    for (UIButton *button in _buttons) {
        CGSize fit = [button sizeThatFits:CGSizeMake(CGFLOAT_MAX, height)];
        CGFloat h = MIN(fit.height, height), w = ceil(fit.width);
        button.frame = CGRectMake(x, (height - h) / 2, w, h);
        x += w + 8;
    }
    self.contentSize = CGSizeMake(x - 8 + _side, height);

    NSInteger index = [_kinds indexOfObject:@(_picked)];
    if (_pickedInView || index == NSNotFound || self.bounds.size.width <= 0) return;
    _pickedInView = YES;
    CGRect frame = _buttons[(NSUInteger)index].frame;
    if (CGRectGetMaxX(frame) + _side <= self.bounds.size.width) return;
    CGFloat x2 = MIN(CGRectGetMinX(frame) - _side, MAX(0, self.contentSize.width - self.bounds.size.width));
    [self setContentOffset:CGPointMake(x2, 0) animated:NO];
}

@end
