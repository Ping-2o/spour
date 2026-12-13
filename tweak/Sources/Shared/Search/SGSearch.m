// Mod Settings search: see SGSearch.h. The index opens a page only when it is looked into, and the
// root page is indexed as soon as it is made, so the first keystroke has the whole top level to match.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "SGSearch.h"

static NSString *const kSettingsRecents = @"spotifyglass.search.settingsRecents";
static const NSUInteger kIndexDepth = 3;

static NSString *Folded(NSString *text) {
    if (!text) return @"";
    return [[text stringByFoldingWithOptions:NSDiacriticInsensitiveSearch | NSCaseInsensitiveSearch
                                     locale:NSLocale.currentLocale] lowercaseString];
}

static NSArray<NSString *> *Words(NSString *text) {
    NSString *folded = Folded(text);
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [folded componentsSeparatedByCharactersInSet:[[NSCharacterSet alphanumericCharacterSet] invertedSet]]) {
        if (word.length) [words addObject:word];
    }
    return words;
}

#pragma mark - models

@implementation SGSearchItem
@end

@implementation SGSearchHit
- (BOOL)artistPage {
    return [_uri hasPrefix:@"spotify:artist:"];
}
@end

@implementation SGSearchPending
@end

#pragma mark - index

@interface SGSearchIndex ()
- (void)indexPage:(SGModPage *)page trail:(NSString *)trail depth:(NSUInteger)depth;
@end

@implementation SGSearchIndex {
    NSMutableArray<SGSearchItem *> *_mutableItems;
    NSMutableArray<SGSearchPending *> *_queue;
    void (^_grew)(void);
    SGModPage *_root;
    BOOL _stopped;
}

- (instancetype)initWithRoot:(SGModPage *)root grew:(void (^)(void))grew {
    if (!(self = [super init])) return nil;
    _root = root;
    _grew = [grew copy];
    _mutableItems = [NSMutableArray array];
    _queue = [NSMutableArray array];
    [self queuePage:^UIViewController *{ return root; } titled:root.title trail:root.title category:nil tile:nil depth:0];
    [self lookIntoNextPage];
    return self;
}

- (NSArray<SGSearchItem *> *)items {
    return _mutableItems;
}

- (SGSearchItem *)addTitled:(NSString *)title own:(NSString *)own where:(NSString *)where section:(SGModSection *)section on:(UIViewController *(^)(void))open trail:(NSString *)trail tile:(UIImage *)tile {
    if (!title.length) return nil;
    SGSearchItem *item = [SGSearchItem new];
    item.title = title;
    item.place = where.length ? where : (trail ?: _root.title);
    item.category = section.title;
    item.tile = tile;
    item.section = section;
    item.opens = open;
    item.depth = 0;
    item.identifier = [NSString stringWithFormat:@"%@|%@|%@", item.title, item.place, item.category ?: @""];
    item.folded = Folded([@[item.title, item.place, item.category ?: @""] componentsJoinedByString:@" "]);
    item.foldedEnglish = Folded([@[item.title, own ?: @""] componentsJoinedByString:@" "]);
    item.titleWords = Words(item.title);
    item.ownWords = Words(own);
    item.placeWords = Words(item.place);
    [_mutableItems addObject:item];
    return item;
}

- (void)add:(UIViewController *(^)(void))open on:(SGModSection *)section title:(NSString *)title {
    [self addTitled:title own:nil where:_root.title section:section on:open trail:_root.title tile:nil];
}

- (void)queuePage:(UIViewController *(^)(void))open titled:(NSString *)title trail:(NSString *)trail category:(NSString *)category tile:(UIImage *)tile depth:(NSUInteger)depth {
    if (_stopped || !open || depth > kIndexDepth) return;
    SGSearchPending *pending = [SGSearchPending new];
    pending.open = open;
    pending.title = title;
    pending.trail = trail;
    pending.category = category;
    pending.tile = tile;
    pending.depth = depth;
    [_queue addObject:pending];
}

- (SGSearchPending *)next {
    return _queue.firstObject;
}

- (void)lookIntoNextPage {
    if (_stopped) return;
    SGSearchPending *pending = _queue.firstObject;
    if (!pending) return;
    [_queue removeObjectAtIndex:0];
    UIViewController *page = pending.open ? pending.open() : nil;
    if (![page isKindOfClass:SGModPage.class]) return;
    NSUInteger before = _mutableItems.count;
    [self indexPage:(SGModPage *)page trail:pending.title depth:pending.depth + 1];
    if (_mutableItems.count != before && _grew) _grew();
}

- (void)indexPage:(SGModPage *)page trail:(NSString *)trail depth:(NSUInteger)depth {
    if (_stopped) return;
    for (SGModSection *section in page.sections) {
        for (SGModRow *row in section.rows) {
            if (!row.title.length) continue;
            UIViewController *(^open)(void) = row.page;
            SGSearchItem *item = [self addTitled:row.title own:row.subtitle where:page.title section:section on:open trail:trail tile:row.symbol ? SGTileImage(row.symbol) : nil];
            item.depth = depth;
            if (open) [self queuePage:open titled:row.title trail:[NSString stringWithFormat:@"%@ › %@", trail ?: page.title, row.title] category:section.title tile:item.tile depth:depth];
        }
    }
}

- (void)finish {
    [_queue removeAllObjects];
}

- (void)stop {
    _stopped = YES;
    [_queue removeAllObjects];
}

- (NSArray<SGSearchItem *> *)match:(NSString *)query {
    NSArray<NSString *> *words = Words(query);
    if (!words.count) return @[];
    // The pages the first keystroke can reach are opened now, a bounded number of them, so a match
    // finds what is one or two pages down without opening the whole settings tree.
    NSUInteger guard = 0;
    while (_queue.count && _mutableItems.count < 800 && guard++ < 200) [self lookIntoNextPage];
    return [self matchWords:words whole:NO];
}

- (NSArray<SGSearchItem *> *)matchWords:(NSArray<NSString *> *)words whole:(BOOL)whole {
    if (!words.count) return _mutableItems.copy;
    NSMutableArray<NSDictionary *> *scored = [NSMutableArray array];
    for (SGSearchItem *item in _mutableItems) {
        NSInteger score = 0;
        BOOL matches = YES;
        for (NSString *word in words) {
            BOOL inTitle = [item.folded rangeOfString:word].location != NSNotFound;
            if (!inTitle) {
                matches = NO;
                break;
            }
            score += [Folded(item.title) hasPrefix:word] ? 4 : 2;
            if ([item.placeWords containsObject:word]) score += 1;
            if ([Folded(item.category ?: @"") containsString:word]) score += 1;
        }
        if (matches && whole && item.titleWords.count > 1) score += 1;
        if (matches) [scored addObject:@{@"item": item, @"score": @(score)}];
    }
    [scored sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        NSInteger left = [a[@"score"] integerValue], right = [b[@"score"] integerValue];
        if (left != right) return left > right ? NSOrderedAscending : NSOrderedDescending;
        return [((SGSearchItem *)a[@"item"]).title compare:((SGSearchItem *)b[@"item"]).title];
    }];
    NSMutableArray<SGSearchItem *> *results = [NSMutableArray arrayWithCapacity:scored.count];
    for (NSDictionary *entry in scored) [results addObject:entry[@"item"]];
    return results;
}

- (SGSearchItem *)itemWithIdentifier:(NSString *)identifier {
    for (SGSearchItem *item in _mutableItems) if ([item.identifier isEqualToString:identifier]) return item;
    return nil;
}

- (SGSearchItem *)rootItemTitled:(NSString *)title {
    for (SGSearchItem *item in _mutableItems) if ([item.title isEqualToString:title]) return item;
    return nil;
}

@end

#pragma mark - the page

@interface SGSearchRoot () <UITextFieldDelegate>
@end

@implementation SGSearchRoot {
    SGSearchIndex *_index;
    UITextField *_field;
    NSArray<SGSearchItem *> *_hits;
    NSString *_query;
    NSArray<SGModSection *> *_sections;
}

- (instancetype)initWithTitle:(NSString *)title sections:(NSArray<SGModSection *> *)sections {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = title;
    _sections = [sections copy];
    _hits = @[];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.backgroundColor = SGPageBackground();
    UIView *header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 56)];
    _field = [[UITextField alloc] initWithFrame:CGRectMake(16, 8, header.bounds.size.width - 32, 40)];
    _field.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _field.placeholder = @"Search settings";
    _field.returnKeyType = UIReturnKeySearch;
    _field.clearButtonMode = UITextFieldViewModeWhileEditing;
    _field.textColor = UIColor.whiteColor;
    _field.backgroundColor = SGCardBackground();
    _field.layer.cornerRadius = 10;
    _field.layer.cornerCurve = kCACornerCurveContinuous;
    _field.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 40)];
    _field.leftViewMode = UITextFieldViewModeAlways;
    _field.delegate = self;
    [_field addTarget:self action:@selector(typed) forControlEvents:UIControlEventEditingChanged];
    [header addSubview:_field];
    self.tableView.tableHeaderView = header;

    SGModPage *root = [[SGModPage alloc] initWithTitle:self.title intro:nil sections:_sections footer:nil];
    __weak SGSearchRoot *weakSelf = self;
    _index = [[SGSearchIndex alloc] initWithRoot:root grew:^{
        [weakSelf.tableView reloadData];
    }];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (void)typed {
    _query = _field.text;
    _hits = _query.length ? [_index match:_query] : @[];
    [self.tableView reloadData];
}

#pragma mark recents

static NSArray<NSString *> *SettingsRecents(void) {
    NSArray *stored = [NSUserDefaults.standardUserDefaults arrayForKey:kSettingsRecents];
    NSMutableArray<NSString *> *recents = [NSMutableArray array];
    for (id entry in stored) if ([entry isKindOfClass:NSString.class] && ((NSString *)entry).length) [recents addObject:entry];
    return recents;
}

static void RememberSetting(NSString *query) {
    if (!query.length) return;
    NSMutableArray<NSString *> *recents = [SettingsRecents() mutableCopy];
    [recents removeObject:query];
    [recents insertObject:query atIndex:0];
    while (recents.count > 8) [recents removeLastObject];
    [NSUserDefaults.standardUserDefaults setObject:recents forKey:kSettingsRecents];
}

static void ForgetSettings(void) {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:kSettingsRecents];
}

#pragma mark table

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    if (_query.length) return (NSInteger)_hits.count;
    NSInteger recents = (NSInteger)SettingsRecents().count;
    return recents ? recents + 1 : 0;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    return SGSectionHeader(table, _query.length ? @"Results" : @"Recent searches");
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return SGSectionHeaderHeight;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = SGDequeueCell(table, @"search");
    if (_query.length) {
        SGSearchItem *item = _hits[(NSUInteger)path.row];
        NSString *subtitle = item.category.length ? [NSString stringWithFormat:@"%@ · %@", item.place, item.category] : item.place;
        SGFillCell(cell, item.title, subtitle, nil, @"magnifyingglass");
    } else {
        NSArray<NSString *> *recents = SettingsRecents();
        if ((NSUInteger)path.row < recents.count) {
            SGFillCell(cell, recents[(NSUInteger)path.row], nil, nil, @"clock.arrow.circlepath");
        } else {
            SGFillCell(cell, @"Clear recent searches", nil, SGRed(), @"xmark");
        }
    }
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (!_query.length) {
        NSArray<NSString *> *recents = SettingsRecents();
        if ((NSUInteger)path.row < recents.count) {
            _field.text = recents[(NSUInteger)path.row];
            [self typed];
        } else {
            ForgetSettings();
            [table reloadData];
        }
        return;
    }
    SGSearchItem *item = _hits[(NSUInteger)path.row];
    RememberSetting(_query);
    UIViewController *page = item.opens ? item.opens() : nil;
    if (page) SGShowPage(self, page);
}

#pragma mark field

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (BOOL)textFieldShouldClear:(UITextField *)field {
    _query = nil;
    _hits = @[];
    [self.tableView reloadData];
    return YES;
}

@end
