// The tab editor and its cells: see TabEditor.h. Ported from Chroma's SGRTabEditor,
// SGRTabCell, SGRTabPreviewCell, SGRNameCell, SGRIconCell, SGRControlsBandCell,
// SGRIconControls and SGRTabLinkPickerPage. The layout and the copy are inferred from the
// member dump and the strings ("Add a Tab", "Choose a Spotify page or enter a custom link",
// "Tap a tab to rename it or change its icon.", "Title too short - remove a button",
// "“%@” leaves the tab bar.").
#import "Core/SGCore.h"
#import "TabEditor.h"
#import "Navbar.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Navigation/Links.h"
#import "Redesigned/Kit/SGRTokens.h"
#import "Headers/SPTEncoreIconView.h"
#import <objc/message.h>

// The catalog the editor shows when the tab has no icon of its own.
static NSArray<NSString *> *encoreNames(void) {
    return @[@"home", @"search", @"collection", @"heart", @"playlist", @"album", @"artist",
             @"podcasts", @"audiobook", @"downloaded", @"bookmark", @"browse", @"star", @"user",
             @"events", @"queue", @"plus", @"radio", @"gears", @"spotifyLogo"];
}

static NSArray<NSString *> *symbolNames(void) {
    return @[@"house.fill", @"magnifyingglass", @"music.note.list", @"heart.fill", @"play.square.stack",
             @"square.stack", @"person.crop.circle", @"mic.fill", @"book.fill", @"arrow.down.circle",
             @"bookmark.fill", @"square.grid.2x2", @"star.fill", @"person.fill", @"calendar",
             @"list.bullet", @"plus", @"dot.radiowaves.left.and.right", @"gearshape.fill", @"music.note"];
}

static BOOL hasInk(UIImage *image) {
    CGImageRef cg = image.CGImage;
    if (!cg) return image != nil;
    size_t width = CGImageGetWidth(cg), height = CGImageGetHeight(cg);
    if (!width || !height) return NO;
    NSMutableData *pixels = [NSMutableData dataWithLength:width * height];
    CGContextRef context = CGBitmapContextCreate(pixels.mutableBytes, width, height, 8, width, NULL, (CGBitmapInfo)kCGImageAlphaOnly);
    if (!context) return NO;
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), cg);
    CGContextRelease(context);
    const uint8_t *alpha = pixels.bytes;
    for (size_t i = 0; i < pixels.length; i++) if (alpha[i] > 16) return YES;
    return NO;
}

static UIImage *renderLayer(CALayer *layer, CGSize size) {
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [layer renderInContext:context.CGContext];
    }];
    return hasInk(image) ? [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate] : nil;
}

// A tab's glyph, from either catalog, drawn at `size` in white so the views can tint it.
static UIImage *iconImage(NSString *name, BOOL symbol, CGSize size) {
    if (!name.length) return nil;
    if (symbol) {
        UIImageConfiguration *configuration = [UIImageSymbolConfiguration configurationWithPointSize:MIN(size.width, size.height) weight:UIImageSymbolWeightMedium];
        UIImage *image = [UIImage systemImageNamed:name withConfiguration:configuration];
        return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    Class icon = NSClassFromString(@"SPTEncoreIcon");
    Class viewClass = NSClassFromString(@"SPTEncoreIconView");
    SEL glyphSel = NSSelectorFromString(name);
    if (icon && viewClass && [icon respondsToSelector:glyphSel]) {
        id glyph = ((id (*)(id, SEL))objc_msgSend)(icon, glyphSel);
        SPTEncoreIconView *view = glyph ? [[viewClass alloc] initWithIcon:glyph] : nil;
        if (view) {
            view.frame = (CGRect){CGPointZero, size};
            [view setForegroundColor:UIColor.whiteColor];
            [view layoutIfNeeded];
            return renderLayer(view.layer, size);
        }
    }
    return nil;
}

static BOOL entryIsStock(NSDictionary *entry) {
    return ![entry[SGRNavbarURI] isKindOfClass:NSString.class] || ![entry[SGRNavbarURI] length];
}

#pragma mark - SGRIconControls

@implementation SGRIconControls

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _catalog = [[UISegmentedControl alloc] initWithItems:@[@"Spotify Encore", @"SF Symbols"]];
    _catalog.selectedSegmentIndex = 0;
    [self addSubview:_catalog];

    _search = [[UISearchTextField alloc] initWithFrame:CGRectZero];
    _search.placeholder = @"Search all icons";
    _search.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _search.autocorrectionType = UITextAutocorrectionTypeNo;
    [self addSubview:_search];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    _catalog.frame = CGRectMake(0, 0, width, 32);
    _search.frame = CGRectMake(0, height - 36, width, 36);
}

@end

#pragma mark - SGRControlsBandCell

@implementation SGRControlsBandCell

- (void)applyLayoutAttributes:(UICollectionViewLayoutAttributes *)attributes {
    [super applyLayoutAttributes:attributes];
    if (_moved) _moved(attributes);
}

@end

#pragma mark - SGRIconCell

@implementation SGRIconCell {
    UIView *_ring;
    UIImageView *_glyph;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _ring = [UIView new];
    _ring.userInteractionEnabled = NO;
    _ring.layer.cornerRadius = 14;
    _ring.layer.cornerCurve = kCACornerCurveContinuous;
    [self.contentView addSubview:_ring];

    _glyph = [UIImageView new];
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.tintColor = SGRPrimary();
    [self.contentView addSubview:_glyph];
    return self;
}

- (void)showGlyph:(UIImage *)glyph chosen:(BOOL)chosen {
    _glyph.image = glyph;
    _ring.backgroundColor = chosen ? [SGRAccent() colorWithAlphaComponent:0.22] : UIColor.clearColor;
    _ring.layer.borderWidth = chosen ? 1.5 : 0;
    _ring.layer.borderColor = chosen ? SGRAccent().CGColor : NULL;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.contentView.alpha = highlighted ? 0.5 : 1;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    _ring.frame = CGRectMake((CGRectGetWidth(bounds) - 40) / 2, (CGRectGetHeight(bounds) - 40) / 2, 40, 40);
    _glyph.frame = _ring.frame;
}

@end

#pragma mark - SGRNameCell

@implementation SGRNameCell

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _field = [[UITextField alloc] initWithFrame:CGRectZero];
    _field.placeholder = @"Name";
    _field.clearButtonMode = UITextFieldViewModeWhileEditing;
    _field.returnKeyType = UIReturnKeyDone;
    _field.borderStyle = UITextBorderStyleNone;
    [self.contentView addSubview:_field];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    _field.frame = CGRectInset(bounds, 16, 0);
}

@end

#pragma mark - SGRTabPreviewCell

@implementation SGRTabPreviewCell {
    UIView *_lozenge;
    UIImageView *_glyph;
    UILabel *_title;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _lozenge = [UIView new];
    _lozenge.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    [self.contentView addSubview:_lozenge];
    _glyph = [UIImageView new];
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.tintColor = SGRPrimary();
    [self.contentView addSubview:_glyph];
    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    _title.textColor = SGRPrimary();
    [self.contentView addSubview:_title];
    return self;
}

- (void)showGlyph:(UIImage *)glyph title:(NSString *)title {
    _glyph.image = glyph;
    _title.text = title;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    _lozenge.frame = CGRectInset(bounds, 2, 4);
    _lozenge.layer.cornerRadius = CGRectGetHeight(_lozenge.bounds) / 2;
    _lozenge.layer.cornerCurve = kCACornerCurveContinuous;
    _glyph.frame = CGRectMake(CGRectGetMinX(bounds) + 10, CGRectGetMidY(bounds) - 10, 20, 20);
    _title.frame = CGRectMake(CGRectGetMaxX(_glyph.frame) + 6, 0, CGRectGetWidth(bounds) - CGRectGetMaxX(_glyph.frame) - 12, CGRectGetHeight(bounds));
}

@end

#pragma mark - SGRTabCell

@implementation SGRTabCell {
    UIButton *_check;
    UIImageView *_glyph;
    UILabel *_title;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _check = [UIButton buttonWithType:UIButtonTypeSystem];
    [_check addTarget:self action:@selector(checkTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_check];

    _glyph = [UIImageView new];
    _glyph.contentMode = UIViewContentModeCenter;
    [self.contentView addSubview:_glyph];

    _title = [UILabel new];
    [self.contentView addSubview:_title];
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    return self;
}

- (void)showEntry:(NSDictionary *)entry {
    BOOL hidden = [entry[SGRNavbarHidden] boolValue];
    NSString *image = entry[SGRNavbarIcon] ?: @"star";
    BOOL symbol = [entry[SGRNavbarSymbol] boolValue];
    _glyph.image = iconImage(image, symbol, CGSizeMake(24, 24));
    _glyph.tintColor = hidden ? SGGrey() : SGRSecondary();
    _title.text = entry[SGRNavbarTitle] ?: entry[SGRNavbarID];
    _title.textColor = hidden ? SGGrey() : SGRPrimary();
    [_check setImage:[UIImage systemImageNamed:hidden ? @"circle" : @"checkmark.circle.fill"] forState:UIControlStateNormal];
    _check.tintColor = hidden ? SGGrey() : SGGreen();
    [self setNeedsLayout];
}

- (void)checkTapped {
    if (_toggled) _toggled();
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    _check.frame = CGRectMake(12, 0, 30, CGRectGetHeight(bounds));
    _glyph.frame = CGRectMake(CGRectGetMaxX(_check.frame) + 8, 0, 26, CGRectGetHeight(bounds));
    _title.frame = CGRectMake(CGRectGetMaxX(_glyph.frame) + 8, 0, CGRectGetWidth(bounds) - CGRectGetMaxX(_glyph.frame) - 20, CGRectGetHeight(bounds));
}

@end

#pragma mark - the editor

static NSString *const kNameItem = @"name";
static NSString *const kIconNameItem = @"iconName";
static NSString *const kIconOnlyItem = @"iconOnly";
static NSString *const kLinkItem = @"link";
static NSString *const kKeyboardItem = @"keyboard";
static NSString *const kCompactItem = @"compact";
static NSString *const kTintItem = @"tint";
static NSString *const kStockItem = @"stock";
static NSString *const kRemoveItem = @"remove";
static NSString *const kBandItem = @"band";

@interface SGRTabEditor () <UICollectionViewDelegate, UITextFieldDelegate, UISearchTextFieldDelegate>
@end

@implementation SGRTabEditor {
    NSDictionary *_original;
    NSMutableDictionary *_draft;
    UICollectionView *_list;
    UICollectionViewDiffableDataSource<NSNumber *, NSString *> *_source;
    SGRIconControls *_controls;
    NSArray<NSArray<NSString *> *> *_sections;
    SGRIconCatalog _catalog;
    NSString *_query;
    unsigned long long _searchGeneration;
}

- (instancetype)initWithEntry:(NSDictionary *)entry {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _original = [entry copy] ?: @{};
    _draft = [_original mutableCopy];
    _sections = @[];
    return self;
}

- (BOOL)isStock {
    return entryIsStock(_original);
}

- (NSString *)shownTitle {
    NSString *title = _draft[SGRNavbarTitle];
    return title.length ? title : @"Tab";
}

- (NSDictionary *)shownEntry {
    return [_draft copy];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    self.title = [self shownTitle];

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(done)];

    UICollectionViewCompositionalLayout *layout = [[UICollectionViewCompositionalLayout alloc] initWithSectionProvider:^NSCollectionLayoutSection *(NSInteger index, id<NSCollectionLayoutEnvironment> environment) {
        BOOL grid = index == 3;
        NSCollectionLayoutDimension *height = [NSCollectionLayoutDimension estimatedDimension:grid ? 56 : 52];
        NSCollectionLayoutSize *itemSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:height];
        NSCollectionLayoutItem *item = [NSCollectionLayoutItem itemWithLayoutSize:itemSize];
        NSCollectionLayoutSize *groupSize = [NSCollectionLayoutSize sizeWithWidthDimension:[NSCollectionLayoutDimension fractionalWidthDimension:1] heightDimension:height];
        NSCollectionLayoutGroup *group = grid
            ? [NSCollectionLayoutGroup horizontalGroupWithLayoutSize:groupSize repeatingSubitem:item count:4]
            : [NSCollectionLayoutGroup verticalGroupWithLayoutSize:groupSize subitems:@[item]];
        NSCollectionLayoutSection *section = [NSCollectionLayoutSection sectionWithGroup:group];
        section.contentInsets = NSDirectionalEdgeInsetsMake(grid ? 4 : 6, 16, grid ? 4 : 6, 16);
        return section;
    }];
    _list = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _list.backgroundColor = UIColor.clearColor;
    _list.delegate = self;
    _list.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    [_list registerClass:SGRNameCell.class forCellWithReuseIdentifier:@"name"];
    [_list registerClass:SGRIconCell.class forCellWithReuseIdentifier:@"icon"];
    [_list registerClass:SGRControlsBandCell.class forCellWithReuseIdentifier:@"band"];
    [_list registerClass:UICollectionViewListCell.class forCellWithReuseIdentifier:@"action"];
    [self.view addSubview:_list];

    _controls = [SGRIconControls new];
    [_controls.catalog addTarget:self action:@selector(catalogChanged:) forControlEvents:UIControlEventValueChanged];
    _controls.search.delegate = self;
    [_controls.search addTarget:self action:@selector(searchChanged:) forControlEvents:UIControlEventEditingChanged];

    [self makeSource];
    [self refresh];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _list.frame = self.view.bounds;
    [self placeControls];
}

- (void)placeControls {
    SGRControlsBandCell *band = (SGRControlsBandCell *)[_list cellForItemAtIndexPath:[NSIndexPath indexPathForItem:0 inSection:0]];
    _controls.frame = band.contentView.bounds;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self placeControls];
}

- (void)scrollViewDidChangeAdjustedContentInset:(UIScrollView *)scrollView {
    [self placeControls];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationController.navigationBarHidden = NO;
    // The link picker edits the draft while this page is away.
    [self refresh];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    // Pushing the link picker over this page also disappears it; only leaving for good counts.
    if (!self.isMovingFromParentViewController && !self.isBeingDismissed) return;
    if (self.dismissed) self.dismissed();
}

- (NSArray<NSString *> *)sectionAt:(NSInteger)index {
    return index >= 0 && index < (NSInteger)_sections.count ? _sections[(NSUInteger)index] : @[];
}

#pragma mark model

- (NSArray<NSString *> *)actionItems {
    NSMutableArray *items = [NSMutableArray arrayWithObjects:kIconNameItem, kIconOnlyItem, nil];
    if (![self isStock]) [items addObject:kLinkItem];
    [items addObject:kKeyboardItem];
    [items addObject:kCompactItem];
    [items addObject:kTintItem];
    if ([self isStock]) [items addObject:kStockItem]; else [items addObject:kRemoveItem];
    return items;
}

- (NSArray<NSString *> *)iconItems {
    BOOL symbol = _catalog == SGRIconCatalogSymbols;
    NSArray<NSString *> *all = symbol ? symbolNames() : encoreNames();
    NSString *query = [_query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
    if (!query.length) return all;
    NSMutableArray *matching = [NSMutableArray array];
    for (NSString *name in all) if ([name.lowercaseString containsString:query]) [matching addObject:name];
    if (symbol && !matching.count && [UIImage systemImageNamed:query]) [matching addObject:query];
    return matching;
}

- (void)makeSource {
    __weak typeof(self) weakSelf = self;
    _source = [[UICollectionViewDiffableDataSource alloc] initWithCollectionView:_list cellProvider:^UICollectionViewCell *(UICollectionView *collectionView, NSIndexPath *path, NSString *item) {
        return [weakSelf cellAt:path item:item];
    }];
}

- (UICollectionViewCell *)cellAt:(NSIndexPath *)path item:(NSString *)item {
    __weak typeof(self) weakSelf = self;
    if ([item isEqualToString:kBandItem]) {
        SGRControlsBandCell *cell = [_list dequeueReusableCellWithReuseIdentifier:@"band" forIndexPath:path];
        [cell.contentView addSubview:_controls];
        cell.moved = ^(UICollectionViewLayoutAttributes *attributes) {
            [weakSelf placeControls];
        };
        _controls.frame = cell.contentView.bounds;
        return cell;
    }
    if ([item isEqualToString:kNameItem]) {
        SGRNameCell *cell = [_list dequeueReusableCellWithReuseIdentifier:@"name" forIndexPath:path];
        cell.owner = self;
        cell.field.delegate = self;
        [cell.field removeTarget:nil action:NULL forControlEvents:UIControlEventAllEvents];
        [cell.field addTarget:self action:@selector(nameChanged:) forControlEvents:UIControlEventEditingChanged];
        [cell.field addTarget:self action:@selector(nameEnded:) forControlEvents:UIControlEventEditingDidEnd];
        [self fillName:cell];
        return cell;
    }
    if (path.section == 3) {
        SGRIconCell *cell = [_list dequeueReusableCellWithReuseIdentifier:@"icon" forIndexPath:path];
        BOOL symbol = _catalog == SGRIconCatalogSymbols;
        UIImage *glyph = iconImage(item, symbol, CGSizeMake(26, 26));
        NSString *chosenIcon = _draft[SGRNavbarIcon];
        BOOL chosen = [chosenIcon isEqualToString:item] && ([_draft[SGRNavbarSymbol] boolValue] == symbol);
        [cell showGlyph:glyph chosen:chosen];
        return cell;
    }
    UICollectionViewListCell *cell = [_list dequeueReusableCellWithReuseIdentifier:@"action" forIndexPath:path];
    UIListContentConfiguration *content = [UIListContentConfiguration subtitleCellConfiguration];
    content.text = [self labelFor:item];
    content.secondaryText = [self detailFor:item];
    content.image = [self symbolFor:item] ? [UIImage systemImageNamed:[self symbolFor:item]] : nil;
    if ([item isEqualToString:kRemoveItem]) content.textProperties.color = SGRed();
    cell.contentConfiguration = content;
    return cell;
}

- (NSString *)labelFor:(NSString *)item {
    if ([item isEqualToString:kIconNameItem]) return @"Icon and Name";
    if ([item isEqualToString:kIconOnlyItem]) return @"Icon Only";
    if ([item isEqualToString:kLinkItem]) return @"Icon and Link";
    if ([item isEqualToString:kKeyboardItem]) return @"Open with Keyboard";
    if ([item isEqualToString:kCompactItem]) return @"Scroll Long Titles";
    if ([item isEqualToString:kTintItem]) return @"Tint with Album Colour";
    if ([item isEqualToString:kStockItem]) return @"Use Spotify's icon and name";
    if ([item isEqualToString:kRemoveItem]) return @"Remove from Tab Bar";
    return item;
}

- (NSString *)detailFor:(NSString *)item {
    if ([item isEqualToString:kIconNameItem]) return _draft[SGRNavbarIcon] ? _draft[SGRNavbarIcon] : nil;
    if ([item isEqualToString:kIconOnlyItem]) return [self compact] ? @"On" : @"Off";
    if ([item isEqualToString:kLinkItem]) return _draft[SGRNavbarURI];
    if ([item isEqualToString:kKeyboardItem]) return SGFlag(SGRKeyNavbarSearchKeyboard, NO) ? @"On" : @"Off";
    if ([item isEqualToString:kCompactItem]) return SGFlag(SGRKeyCustomTabCompact, NO) ? @"On" : @"Off";
    if ([item isEqualToString:kTintItem]) return SGFlag(@"spotifyglass.redesign.tab.tint", NO) ? @"On" : @"Off";
    return nil;
}

- (NSString *)symbolFor:(NSString *)item {
    if ([item isEqualToString:kIconNameItem]) return @"textformat";
    if ([item isEqualToString:kIconOnlyItem]) return @"character";
    if ([item isEqualToString:kLinkItem]) return @"link";
    if ([item isEqualToString:kKeyboardItem]) return @"keyboard";
    if ([item isEqualToString:kCompactItem]) return @"text.alignleft";
    if ([item isEqualToString:kTintItem]) return @"paintpalette";
    if ([item isEqualToString:kStockItem]) return @"arrow.uturn.backward";
    if ([item isEqualToString:kRemoveItem]) return @"trash";
    return nil;
}

- (BOOL)compact {
    return [_draft[SGRNavbarCompact] boolValue] || SGFlag(SGRKeyCustomTabCompact, NO);
}

- (void)fillName:(SGRNameCell *)cell {
    cell.field.text = _draft[SGRNavbarTitle];
}

- (void)fillRow:(UITableViewCell *)row item:(NSString *)item {
    if ([row isKindOfClass:SGRTabCell.class]) [(SGRTabCell *)row showEntry:_draft];
}

- (void)nameChanged:(UITextField *)field {
    _draft[SGRNavbarTitle] = field.text ?: @"";
    self.title = [self shownTitle];
}

- (void)nameEnded:(UITextField *)field {
    [self nameChanged:field];
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (void)catalogChanged:(UISegmentedControl *)segmented {
    _catalog = (SGRIconCatalog)segmented.selectedSegmentIndex;
    [self refresh];
}

- (void)searchChanged:(UISearchTextField *)field {
    _query = [field.text copy];
    unsigned long long generation = ++_searchGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (generation == self->_searchGeneration) [self refresh];
    });
}

- (void)refresh {
    _sections = @[@[kBandItem], @[kNameItem], [self actionItems], [self iconItems]];
    NSDiffableDataSourceSnapshot<NSNumber *, NSString *> *snapshot = [NSDiffableDataSourceSnapshot new];
    for (NSUInteger i = 0; i < _sections.count; i++) {
        [snapshot appendSectionsWithIdentifiers:@[@(i)]];
        [snapshot appendItemsWithIdentifiers:_sections[i] intoSectionWithIdentifier:@(i)];
    }
    [_source applySnapshot:snapshot animatingDifferences:NO];
}

- (void)reconfigure:(NSString *)item {
    NSDiffableDataSourceSnapshot<NSNumber *, NSString *> *snapshot = _source.snapshot;
    if ([snapshot itemIdentifiers].count == 0) return;
    [snapshot reconfigureItemsWithIdentifiers:@[item]];
    [_source applySnapshot:snapshot animatingDifferences:NO];
}

- (void)applySnapshot {
    [self refresh];
}

#pragma mark picks

- (BOOL)collectionView:(UICollectionView *)collectionView shouldHighlightItemAtIndexPath:(NSIndexPath *)path {
    return path.section >= 2;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)path {
    [collectionView deselectItemAtIndexPath:path animated:YES];
    NSString *item = [_source itemIdentifierForIndexPath:path];
    if (path.section == 3) {
        _draft[SGRNavbarIcon] = item;
        _draft[SGRNavbarSymbol] = @(_catalog == SGRIconCatalogSymbols);
        [self refresh];
        return;
    }
    if ([item isEqualToString:kIconOnlyItem]) {
        _draft[SGRNavbarCompact] = @(![self compact]);
    } else if ([item isEqualToString:kKeyboardItem]) {
        SGSetEnabled(SGRKeyNavbarSearchKeyboard, !SGFlag(SGRKeyNavbarSearchKeyboard, NO));
    } else if ([item isEqualToString:kCompactItem]) {
        SGSetEnabled(SGRKeyCustomTabCompact, !SGFlag(SGRKeyCustomTabCompact, NO));
    } else if ([item isEqualToString:kTintItem]) {
        NSString *key = @"spotifyglass.redesign.tab.tint";
        SGSetEnabled(key, !SGFlag(key, NO));
    } else if ([item isEqualToString:kStockItem]) {
        [_draft removeObjectForKey:SGRNavbarIcon];
        [_draft removeObjectForKey:SGRNavbarSymbol];
        [_draft removeObjectForKey:SGRNavbarCompact];
    } else if ([item isEqualToString:kLinkItem]) {
        SGRTabLinkPickerPage *picker = [[SGRTabLinkPickerPage alloc] initWithDraft:_draft];
        [self.navigationController pushViewController:picker animated:YES];
    } else if ([item isEqualToString:kRemoveItem]) {
        [self confirmRemove];
        return;
    }
    [self refresh];
}

#pragma mark leaving

- (void)confirmRemove {
    NSString *name = [self shownTitle];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Delete “%@”?", name]
                                                                   message:@"This can't be undone."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Remove" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        self->_draft[SGRNavbarRemoved] = @YES;
        [self done];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)cancel {
    [self dismiss:NO];
}

- (void)done {
    NSString *title = [_draft[SGRNavbarTitle] isKindOfClass:NSString.class] ? _draft[SGRNavbarTitle] : @"";
    if (title.length < 2 && ![_draft[SGRNavbarRemoved] boolValue]) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Title too short - remove a button"
                                                                       message:@"Give the tab a name of its own, or remove it."
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    if (_changed) _changed([_draft copy]);
    [self dismiss:YES];
}

- (void)dismiss:(BOOL)changed {
    [self.navigationController popViewControllerAnimated:YES];
    if (!self.navigationController && self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
    if (changed && !_changed) {
        SGLog(@"navbar: editor finished with %@", _draft);
    }
}

@end

#pragma mark - SGRTabLinkPickerPage

@implementation SGRTabLinkPickerPage {
    NSMutableDictionary *_draft;
    NSArray<NSDictionary *> *_presets;
}

// The presets the dispatcher can send somewhere: when it cannot be asked, every preset stays.
static NSArray<NSDictionary *> *openablePresets(void) {
    NSMutableArray<NSDictionary *> *kept = [NSMutableArray array];
    for (NSDictionary *preset in SGRTabPresets()) {
        NSString *via = nil;
        SGLinkRoute route = SGSpotifyURIRoute([NSURL URLWithString:preset[SGRNavbarURI]], &via);
        SGLog(@"navbar: preset %@ -> %@", preset[SGRNavbarURI],
              route == SGLinkRouteOpens ? via : route == SGLinkRouteNone ? @"no handler, left out" : @"unknown");
        if (route != SGLinkRouteNone) [kept addObject:preset];
    }
    return kept;
}

- (instancetype)initWithDraft:(NSMutableDictionary *)draft {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    _draft = draft ?: [NSMutableDictionary dictionary];
    _presets = openablePresets();
    self.title = @"Add a Tab";
    return self;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return 2;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (NSInteger)_presets.count : 1;
}

- (NSDictionary *)presetAt:(NSIndexPath *)path {
    return path.section == 0 && path.row < (NSInteger)_presets.count ? _presets[(NSUInteger)path.row] : nil;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    return SGSectionHeader(table, section == 0 ? @"Spotify's pages" : @"Custom link");
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return SGSectionHeaderHeight;
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return CGFLOAT_MIN;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = SGDequeueCell(table, @"link");
    NSDictionary *preset = [self presetAt:path];
    if (preset) {
        SGFillCell(cell, preset[SGRNavbarTitle], preset[SGRNavbarURI], nil, nil);
    } else {
        SGFillCell(cell, @"Enter a custom link…", @"spotify:playlist:… or open.spotify.com/…", nil, @"link");
    }
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    NSDictionary *preset = [self presetAt:path];
    if (preset) {
        _draft[SGRNavbarTitle] = preset[SGRNavbarTitle];
        _draft[SGRNavbarURI] = preset[SGRNavbarURI];
        _draft[SGRNavbarIcon] = preset[SGRNavbarIcon];
        _draft[SGRNavbarSymbol] = @NO;
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Add a Link"
                                                                   message:@"Paste a Spotify share link or enter a spotify: URI."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"spotify:playlist:…";
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Use Link" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSURL *url = SGRNavbarTabURL(alert.textFields.firstObject.text);
        if (!url) {
            [self showLinkError:@"Enter a Spotify share link or spotify: URI."];
            return;
        }
        NSString *via = nil;
        SGLinkRoute route = SGSpotifyURIRoute(url, &via);
        if (route == SGLinkRouteNone) {
            [self showLinkError:[NSString stringWithFormat:@"Spotify has nowhere to open %@.", url.absoluteString]];
            return;
        }
        self->_draft[SGRNavbarTitle] = alert.textFields.firstObject.text;
        self->_draft[SGRNavbarURI] = url.absoluteString;
        self->_draft[SGRNavbarIcon] = @"star";
        self->_draft[SGRNavbarSymbol] = @NO;
        [self.navigationController popViewControllerAnimated:YES];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)showLinkError:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Can't use that link" message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
