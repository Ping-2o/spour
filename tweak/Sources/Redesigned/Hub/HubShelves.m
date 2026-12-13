// The Hub's shelves: the horizontal rows of items, rising and people, the looks shelf with its tiles,
// the hero and the setup grid. Each draws bundled content from Shared/Hub and opens a page of the
// same module; none fetches anything.
#import "Redesigned/Hub/Hub.h"
#import "Settings/SGPage.h"

static UILabel *sgHubLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

static void sgHubOpenItem(UIViewController *owner, SGHubItem *item) {
    if (!owner || !item) return;
    SGShowPage(owner, [[SGHubDetail alloc] initWithItem:item]);
}

static void sgHubOpenMaker(UIViewController *owner, SGHubPerson *person) {
    if (!owner || !person) return;
    SGShowPage(owner, [[SGHubMaker alloc] initWithHandle:person.handle name:person.name]);
}

// A tile of an item: a picture drawn from its kind, its name and its maker.
static UIControl *sgHubItemTile(SGHubItem *item, CGFloat width, UIViewController *owner) {
    UIControl *tile = [[UIControl alloc] initWithFrame:CGRectMake(0, 0, width, width + 44)];
    tile.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    tile.layer.cornerRadius = SGRRadiusCard;
    tile.accessibilityLabel = [NSString stringWithFormat:@"%@ by %@", item.name, item.author];

    UIView *picture = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, width)];
    picture.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.18];
    picture.layer.cornerRadius = SGRRadiusCard;
    picture.layer.masksToBounds = YES;
    UIImageView *glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:
        item.kind == SGHubKindLyrics ? @"text.quote" : item.kind == SGHubKindFont ? @"textformat" : @"sparkles"]];
    glyph.tintColor = [SGRPrimary() colorWithAlphaComponent:0.8];
    glyph.contentMode = UIViewContentModeCenter;
    glyph.frame = picture.bounds;
    glyph.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [picture addSubview:glyph];
    [tile addSubview:picture];

    UILabel *name = sgHubLabel(item.name, SGRFont(UIFontTextStyleFootnote, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    name.frame = CGRectMake(10, width + 4, width - 20, 18);
    name.numberOfLines = 1;
    UILabel *by = sgHubLabel([NSString stringWithFormat:@"%@ · %@", item.author, SGHubKindName(item.kind)],
                             SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    by.frame = CGRectMake(10, width + 22, width - 20, 14);
    by.numberOfLines = 1;
    [tile addSubview:name];
    [tile addSubview:by];
    [tile addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
        sgHubOpenItem(owner, item);
    }] forControlEvents:UIControlEventTouchUpInside];
    return tile;
}

@implementation SGHubTrendingView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.showsHorizontalScrollIndicator = NO;
    self.showsVerticalScrollIndicator = NO;
    self.alwaysBounceHorizontal = YES;
    return self;
}

- (void)showItems:(NSArray<SGHubItem *> *)items owner:(UIViewController *)owner locked:(BOOL)locked {
    for (UIView *view in self.subviews) [view removeFromSuperview];
    CGFloat width = MAX(280, CGRectGetWidth(self.bounds));
    CGFloat column = (width - SGRGrid * 3) / 2;
    NSInteger rank = 1;
    CGFloat heights[2] = { 0, 0 };
    NSMutableArray<UIView *> *columns = [NSMutableArray arrayWithObjects:[UIView new], [UIView new], nil];
    for (SGHubItem *item in items) {
        SGHubTrendRow *row = [[SGHubTrendRow alloc] initWithFrame:CGRectMake(0, 0, column, 64)];
        row.item = item;
        row.rank.text = [NSString stringWithFormat:@"%ld", (long)rank];
        [row addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        row.tag = [items indexOfObject:item];
        NSInteger columnIndex = (rank - 1) % 2;
        UIView *host = columns[columnIndex];
        row.frame = CGRectMake(0, heights[columnIndex], column, 64);
        heights[columnIndex] += 64;
        [host addSubview:row];
        rank++;
    }
    CGFloat x = SGRGrid;
    for (UIView *host in columns) {
        host.frame = CGRectMake(x, 0, column, MAX(64, CGRectGetHeight(host.frame)));
        [self addSubview:host];
        x += column + SGRGrid;
    }
    self.contentSize = CGSizeMake(width, MAX(CGRectGetHeight(self.bounds), CGRectGetHeight(columns[0].frame)));
    self.userInteractionEnabled = !locked;
    self.alpha = locked ? 0.5 : 1;
}

- (void)tapped:(SGHubTrendRow *)row {
    SGHubItem *item = row.item;
    UIResponder *responder = self.nextResponder;
    while (responder && ![responder isKindOfClass:UIViewController.class]) responder = responder.nextResponder;
    sgHubOpenItem((UIViewController *)responder, item);
}

- (void)setInset:(CGFloat)inset { _inset = inset; [self setNeedsLayout]; }

+ (CGFloat)height { return 208; }

@end

@implementation SGHubRisingView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.showsHorizontalScrollIndicator = NO;
    return self;
}

- (void)showItems:(NSArray<SGHubItem *> *)items owner:(UIViewController *)owner locked:(BOOL)locked {
    for (UIView *view in self.subviews) [view removeFromSuperview];
    CGFloat width = 190;
    CGFloat x = self.inset;
    for (SGHubItem *item in items) {
        UIView *card = [[UIView alloc] initWithFrame:CGRectMake(x, 0, width, 112)];
        card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        card.layer.cornerRadius = SGRRadiusCard;

        UILabel *name = sgHubLabel(item.name, SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
        name.frame = CGRectMake(12, 10, width - 24, 20);
        UILabel *by = sgHubLabel(item.author, SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
        by.frame = CGRectMake(12, 30, width - 24, 14);
        UILabel *ratio = sgHubLabel([NSString stringWithFormat:@"+%ld%%", (long)(item.before ? (item.week * 100 / MAX(1, item.before) - 100) : item.week)],
                                    SGRFont(UIFontTextStyleTitle3, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge), SGRAccent());
        ratio.frame = CGRectMake(12, 50, width - 24, 26);
        SGHubDayBars *bars = [[SGHubDayBars alloc] initWithFrame:CGRectMake(12, 84, width - 24, 18)];
        bars.days = @[ @(item.before), @(item.week) ];
        bars.ink = SGRSecondary();
        for (UIView *view in @[ name, by, ratio, bars ]) [card addSubview:view];
        [self addSubview:card];
        x += width + SGRGrid;
    }
    self.contentSize = CGSizeMake(MAX(x, CGRectGetWidth(self.bounds)), 112);
    self.userInteractionEnabled = !locked;
    self.alpha = locked ? 0.5 : 1;
}

- (void)setInset:(CGFloat)inset { _inset = inset; }

+ (CGFloat)height { return 112; }

@end

@implementation SGHubPeopleView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.showsHorizontalScrollIndicator = NO;
    return self;
}

- (void)showPeople:(NSArray<SGHubPerson *> *)people owner:(UIViewController *)owner locked:(BOOL)locked {
    for (UIView *view in self.subviews) [view removeFromSuperview];
    CGFloat width = 108;
    CGFloat x = self.inset;
    for (SGHubPerson *person in people) {
        SGHubPersonCard *card = [[SGHubPersonCard alloc] initWithPerson:person locked:locked];
        card.frame = CGRectMake(x, 0, width, 104);
        [card addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        card.tag = [people indexOfObject:person];
        [self addSubview:card];
        x += width + SGRGrid;
    }
    self.contentSize = CGSizeMake(MAX(x, CGRectGetWidth(self.bounds)), 104);
}

- (void)tapped:(SGHubPersonCard *)card {
    UIResponder *responder = self.nextResponder;
    while (responder && ![responder isKindOfClass:UIViewController.class]) responder = responder.nextResponder;
    sgHubOpenMaker((UIViewController *)responder, card.person);
}

- (void)setInset:(CGFloat)inset { _inset = inset; }

+ (CGFloat)height { return 104; }

@end

@implementation SGHubShelfView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.showsHorizontalScrollIndicator = NO;
    return self;
}

- (void)showItems:(NSArray<SGHubItem *> *)items owner:(UIViewController *)owner locked:(BOOL)locked
          screens:(BOOL)screens ranked:(BOOL)ranked {
    for (UIView *view in self.subviews) [view removeFromSuperview];
    CGFloat width = 148;
    CGFloat x = self.inset;
    NSInteger rank = 1;
    for (SGHubItem *item in items) {
        UIControl *tile = sgHubItemTile(item, width, owner);
        tile.frame = CGRectMake(x, 0, width, width + 44);
        tile.tag = [items indexOfObject:item];
        if (ranked) {
            UILabel *badge = sgHubLabel([NSString stringWithFormat:@"%ld", (long)rank], [UIFont systemFontOfSize:11 weight:UIFontWeightBold], SGRPrimary());
            badge.textAlignment = NSTextAlignmentCenter;
            badge.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.55];
            badge.layer.cornerRadius = 9;
            badge.layer.masksToBounds = YES;
            badge.frame = CGRectMake(6, 6, 18, 18);
            [tile addSubview:badge];
        }
        [self addSubview:tile];
        x += width + SGRGrid;
        rank++;
    }
    self.contentSize = CGSizeMake(MAX(x, CGRectGetWidth(self.bounds)), width + 44);
    self.userInteractionEnabled = !locked;
    self.alpha = locked ? 0.5 : 1;
}

- (void)setInset:(CGFloat)inset { _inset = inset; }

+ (CGFloat)heightFor:(NSArray<SGHubItem *> *)items { return items.count ? 192 : 0; }

@end

@implementation SGHubLooksShelf

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.showsHorizontalScrollIndicator = NO;
    return self;
}

- (void)load { [self show:SGHubLocalItems()]; }

- (void)show:(NSArray<SGHubItem *> *)looks {
    _looks = [looks copy];
    for (UIView *view in self.subviews) [view removeFromSuperview];
    CGFloat width = 200;
    CGFloat x = self.inset;
    for (SGHubItem *look in looks) {
        SGHubLookTile *tile = [[SGHubLookTile alloc] initWithFrame:CGRectMake(x, 0, width, [SGHubLookTile heightForWidth:width])];
        tile.look = look;
        __weak typeof(self) weak = self;
        tile.opened = ^(SGHubItem *item) {
            sgHubOpenItem(weak.owner, item);
        };
        [self addSubview:tile];
        x += width + SGRGrid;
    }
    CGFloat height = [SGHubLookTile heightForWidth:width];
    self.contentSize = CGSizeMake(MAX(x, CGRectGetWidth(self.bounds)), height);
}

- (void)setInset:(CGFloat)inset { _inset = inset; [self show:self.looks]; }
- (void)setLooks:(NSArray<SGHubItem *> *)looks { [self show:looks]; }

+ (CGFloat)height { return [SGHubLookTile heightForWidth:200]; }

@end

@implementation SGHubLookTile {
    UIView *_card;
    UILabel *_name;
    UILabel *_line;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _card = [UIView new];
    _card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _card.layer.cornerRadius = SGRRadiusCard;
    _card.layer.masksToBounds = YES;
    [_card addSubview:[[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles"]]];
    _name = sgHubLabel(nil, SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _line = sgHubLabel(nil, SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    [self addSubview:_card];
    [self addSubview:_name];
    [self addSubview:_line];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)setLook:(SGHubItem *)look {
    _look = look;
    _name.text = look.name;
    _line.text = [NSString stringWithFormat:@"%@ · %@", look.author, SGHubKindName(look.kind)];
    self.accessibilityLabel = _name.text;
    [self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.8 : 1;
}

- (void)tapped { if (self.opened) self.opened(self.look); }

+ (CGFloat)heightForWidth:(CGFloat)width { return width * 0.7 + 40; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    _card.frame = CGRectMake(0, 0, width, width * 0.7);
    _card.subviews.firstObject.frame = _card.bounds;
    ((UIImageView *)_card.subviews.firstObject).contentMode = UIViewContentModeCenter;
    ((UIImageView *)_card.subviews.firstObject).tintColor = [SGRPrimary() colorWithAlphaComponent:0.7];
    _name.frame = CGRectMake(2, width * 0.7 + 6, width - 4, 18);
    _line.frame = CGRectMake(2, width * 0.7 + 24, width - 4, 14);
}

@end

@implementation SGHubHeroView {
    UILabel *_title;
    UILabel *_numbers;
    UISegmentedControl *_switch;
    UIButton *_action;
    UIView *_avatar;
    SGHubItem *_item;
    BOOL _allTime;
    BOOL _locked;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    self.layer.cornerRadius = SGRRadiusCard + 4;
    self.layer.masksToBounds = YES;

    _avatar = [UIView new];
    _avatar.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.3];
    _avatar.layer.cornerRadius = 24;
    _avatar.layer.masksToBounds = YES;
    _title = sgHubLabel(nil, SGRFont(UIFontTextStyleTitle3, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _numbers = sgHubLabel(nil, SGRFont(UIFontTextStyleCaption1, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    _switch = [[UISegmentedControl alloc] initWithItems:@[ @"This week", @"All time" ]];
    _switch.selectedSegmentIndex = 0;
    [_switch addTarget:self action:@selector(switchChanged) forControlEvents:UIControlEventValueChanged];
    _action = [UIButton buttonWithType:UIButtonTypeSystem];
    [_action setTitle:@"Open" forState:UIControlStateNormal];
    [_action addTarget:self action:@selector(act) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *view in @[ _avatar, _title, _numbers, _switch, _action ]) [self addSubview:view];
    return self;
}

- (void)showItems:(NSArray<SGHubItem *> *)items days:(NSInteger)days allTime:(BOOL)allTime {
    _item = items.firstObject;
    _allTime = allTime;
    _title.text = _item ? [NSString stringWithFormat:@"%@ by %@", _item.name, _item.author] : @"Nothing shared yet";
    if (_item) {
        _numbers.text = [NSString stringWithFormat:@"%ld phones · %ld hearts · %ld this week",
                         (long)(allTime ? _item.phones : _item.recent), (long)_item.hearts, (long)_item.week];
    } else {
        _numbers.text = @"The Hub comes with the bundled content for now.";
    }
    _switch.selectedSegmentIndex = allTime ? 1 : 0;
    _action.hidden = _item == nil;
    [self setNeedsLayout];
}

- (void)setLocked:(BOOL)locked {
    _locked = locked;
    _switch.enabled = !locked;
    _action.enabled = !locked;
    self.alpha = locked ? 0.6 : 1;
}

- (BOOL)locked { return _locked; }

- (void)switchChanged {
    _allTime = _switch.selectedSegmentIndex == 1;
    if (self.switched) self.switched(_allTime);
}

- (void)act {
    if (!_item) return;
    sgHubOpenItem(self.owner, _item);
}

+ (CGFloat)heightForWidth:(CGFloat)width { return 150; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    _avatar.frame = CGRectMake(SGRGrid * 2, SGRGrid * 2, 48, 48);
    _title.frame = CGRectMake(SGRGrid * 2 + 60, SGRGrid * 2 + 4, width - SGRGrid * 2 - 60 - SGRGrid * 2, 24);
    _numbers.frame = CGRectMake(SGRGrid * 2 + 60, SGRGrid * 2 + 30, width - SGRGrid * 2 - 60 - SGRGrid * 2, 18);
    _switch.frame = CGRectMake(SGRGrid * 2, 82, 190, 30);
    _action.frame = CGRectMake(width - SGRGrid * 2 - 80, 82, 80, 30);
}

@end

@implementation SGHubSetupGrid

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.showsHorizontalScrollIndicator = NO;
    return self;
}

- (void)setTiles:(NSArray<SGHubSetupTile *> *)tiles {
    _tiles = [tiles copy];
    for (UIView *view in self.subviews) [view removeFromSuperview];
    CGFloat width = 150;
    CGFloat x = self.inset;
    for (SGHubSetupTile *tile in tiles) {
        SGHubSetupButton *button = [[SGHubSetupButton alloc] initWithTile:tile];
        button.frame = CGRectMake(x, 0, width, 74);
        [self addSubview:button];
        x += width + SGRGrid;
    }
    self.contentSize = CGSizeMake(MAX(x, CGRectGetWidth(self.bounds)), 74);
}

- (void)setInset:(CGFloat)inset { _inset = inset; self.tiles = self.tiles; }

+ (CGFloat)heightFor:(NSUInteger)count { return count ? 74 : 0; }

@end

@implementation SGHubSetupButton {
    UIView *_card;
    UILabel *_title;
}

- (instancetype)initWithTile:(SGHubSetupTile *)tile {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _card = [UIView new];
    _card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _card.layer.cornerRadius = SGRRadiusCard;
    _card.userInteractionEnabled = NO;
    _title = sgHubLabel(nil, SGRFont(UIFontTextStyleFootnote, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _title.numberOfLines = 2;
    [self addSubview:_card];
    [self addSubview:_title];
    self.tile = tile;
    [self addTarget:self action:@selector(open) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)setTile:(SGHubSetupTile *)tile {
    _tile = tile;
    _title.text = tile.title;
    if (tile.value.length) _title.text = [NSString stringWithFormat:@"%@\n%@", tile.title, tile.value];
    self.accessibilityLabel = tile.title;
}

- (void)open {
    UIResponder *responder = self.nextResponder;
    while (responder && ![responder isKindOfClass:UIViewController.class]) responder = responder.nextResponder;
    UIViewController *page = self.tile.page ? self.tile.page() : nil;
    if (page) SGShowPage((UIViewController *)responder, page);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _card.frame = self.bounds;
    _title.frame = CGRectInset(self.bounds, 12, 10);
}

@end
