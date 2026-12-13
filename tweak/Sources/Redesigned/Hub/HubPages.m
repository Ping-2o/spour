// The Hub's pages: the Hub itself and everything a row opens - a shared item, a maker, search, the
// look browser, one look and the release notes. All of it reads the bundled content of Shared/Hub
// through SGHubFetch; with no service hook the local content answers, and nothing here waits on a
// network. The pages are SGPage, so they push onto Spotify's stack when it can take them.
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

static UIViewController *sgHubOwner(UIView *view) {
    UIResponder *responder = view.nextResponder;
    while (responder && ![responder isKindOfClass:UIViewController.class]) responder = responder.nextResponder;
    return (UIViewController *)responder;
}

static CGFloat sgHubPartHeight(UIView *part, CGFloat width) {
    if ([part isKindOfClass:SGHubHeroView.class]) return [SGHubHeroView heightForWidth:width];
    if ([part isKindOfClass:SGHubNewsView.class]) return [(SGHubNewsView *)part heightForWidth:width];
    if ([part isKindOfClass:SGHubTrendingView.class]) return [SGHubTrendingView height];
    if ([part isKindOfClass:SGHubLooksShelf.class]) return [SGHubLooksShelf height];
    if ([part isKindOfClass:SGHubRisingView.class]) return [SGHubRisingView height];
    if ([part isKindOfClass:SGHubPeopleView.class]) return [SGHubPeopleView height];
    if ([part isKindOfClass:SGHubSetupGrid.class]) return 74;
    if ([part isKindOfClass:SGHubDiscord.class]) return 44;
    if ([part isKindOfClass:SGHubReleaseCard.class]) return 64;
    if ([part isKindOfClass:SGHubShelfView.class]) return 192;
    return 44;
}

void SGHubOpen(UIView *source) {
    UIViewController *owner = sgHubOwner(source);
    if (owner) SGShowPage(owner, [SGHubPageController new]);
}

#pragma mark - the Hub

@implementation SGHubPageController {
    NSArray<UIView *> *_parts;
    NSArray<SGHubItem *> *_heroItems;
    SGHubHeroView *_hero;
    SGHubNewsView *_news;
    SGHubReleaseCard *_release;
    SGHubTrendingView *_trending;
    SGHubLooksShelf *_looks;
    SGHubRisingView *_rising;
    SGHubPeopleView *_people;
    SGHubSetupGrid *_setup;
    SGHubDiscord *_discord;
    BOOL _allTime;
}

+ (NSString *)title { return @"Hub"; }

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = [SGHubPageController title];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.showsVerticalScrollIndicator = YES;
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"magnifyingglass"]
                                                                             style:UIBarButtonItemStylePlain
                                                                            target:self action:@selector(openSearch)];
    [self reload];
}

- (void)openSearch {
    SGShowPage(self, [SGHubSearch new]);
}

- (void)reload {
    SGHubHome *home = SGHubFetch(@"home", nil);
    NSMutableArray<UIView *> *parts = [NSMutableArray array];

    _hero = [[SGHubHeroView alloc] initWithFrame:CGRectMake(0, 0, 320, 150)];
    _hero.owner = self;
    __weak typeof(self) weakSelf = self;
    _hero.switched = ^(BOOL allTime) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        self->_allTime = allTime;
        [self->_hero showItems:self->_heroItems days:7 allTime:allTime];
    };
    _heroItems = home.hero;
    [_hero showItems:home.hero days:home.heroDays allTime:_allTime];
    [parts addObject:_hero];

    _news = [[SGHubNewsView alloc] initWithFrame:CGRectMake(0, 0, 320, 132)];
    _news.inset = SGRGrid * 2;
    _news.items = SGHubFetch(@"news", nil);
    [parts addObject:_news];

    _release = [[SGHubReleaseCard alloc] initWithFrame:CGRectMake(0, 0, 320, 64)];
    _release.newest = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"1.0";
    _release.openNotes = ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (!self) return;
        SGShowPage(self, [[SGHubReleasesController alloc] initWithVersion:self->_release.newest]);
    };
    [parts addObject:_release];

    _trending = [[SGHubTrendingView alloc] initWithFrame:CGRectMake(0, 0, 320, [SGHubTrendingView height])];
    [_trending showItems:home.trending owner:self locked:NO];
    [parts addObject:_trending];

    _looks = [[SGHubLooksShelf alloc] initWithFrame:CGRectMake(0, 0, 320, [SGHubLooksShelf height])];
    _looks.inset = SGRGrid * 2;
    _looks.owner = self;
    [_looks show:home.rows[@"look"] ? home.rows[@"look"].items : SGHubLocalItems()];
    [parts addObject:_looks];

    _rising = [[SGHubRisingView alloc] initWithFrame:CGRectMake(0, 0, 320, [SGHubRisingView height])];
    _rising.inset = SGRGrid * 2;
    [_rising showItems:home.rising owner:self locked:NO];
    [parts addObject:_rising];

    _people = [[SGHubPeopleView alloc] initWithFrame:CGRectMake(0, 0, 320, [SGHubPeopleView height])];
    _people.inset = SGRGrid * 2;
    [_people showPeople:home.people owner:self locked:NO];
    [parts addObject:_people];

    _setup = [[SGHubSetupGrid alloc] initWithFrame:CGRectMake(0, 0, 320, 74)];
    _setup.inset = SGRGrid * 2;
    _setup.tiles = [self setupTiles];
    [parts addObject:_setup];

    _discord = [[SGHubDiscord alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    [parts addObject:_discord];

    _parts = parts;
    [self.tableView reloadData];
}

- (NSArray<SGHubSetupTile *> *)setupTiles {
    NSMutableArray<SGHubSetupTile *> *tiles = [NSMutableArray array];
    for (SGHubKind kind = SGHubKindLook; kind <= SGHubKindFont; kind++) {
        SGHubSetupTile *tile = [SGHubSetupTile new];
        tile.title = SGHubKindName(kind);
        tile.symbol = @"sparkles";
        NSInteger count = 0;
        for (SGHubItem *item in SGHubLocalItems()) if (item.kind == kind) count++;
        tile.value = [NSString stringWithFormat:@"%ld shared", (long)count];
        tile.page = ^UIViewController *{
            SGHubLooksBrowse *browse = [SGHubLooksBrowse new];
            browse.title = SGHubKindName(kind);
            return browse;
        };
        [tiles addObject:tile];
    }
    SGHubSetupTile *account = [SGHubSetupTile new];
    account.title = @"Your account";
    account.value = @"Saved on this iPhone";
    account.symbol = @"person.crop.circle";
    [tiles addObject:account];
    return tiles;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _parts.count; }

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    UIView *part = _parts[indexPath.row];
    return sgHubPartHeight(part, CGRectGetWidth(tableView.bounds)) + 8;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"part";
    SGHubViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[SGHubViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
    cell.held = _parts[indexPath.row];
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath { return NO; }

@end

#pragma mark - detail

@implementation SGHubDetail {
    SGHubItem *_item;
    SGHubLiveScreen *_screen;
    UILabel *_name;
    UILabel *_byline;
    UILabel *_about;
    UIButton *_heart;
    UIButton *_action;
}

- (instancetype)initWithItem:(SGHubItem *)item {
    self = [super initWithStyle:UITableViewStylePlain];
    if (!self) return nil;
    _item = item;
    self.title = item.name;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleSingleLine;
    self.tableView.separatorColor = SGRHairline();

    CGFloat width = CGRectGetWidth(self.view.bounds) - SGRGrid * 4;
    CGFloat phoneWidth = MIN(width * 0.56, 190);
    UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 330)];
    _screen = [[SGHubLiveScreen alloc] initWithItem:_item size:CGSizeMake(phoneWidth, phoneWidth * 1.9)];
    _screen.center = CGPointMake(CGRectGetMidX(head.bounds), 12 + CGRectGetHeight(_screen.bounds) / 2);
    [head addSubview:_screen];

    _name = sgHubLabel(_item.name, SGRFont(UIFontTextStyleTitle3, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _name.textAlignment = NSTextAlignmentCenter;
    _byline = sgHubLabel([self byline], SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    _byline.textAlignment = NSTextAlignmentCenter;
    _about = sgHubLabel([self aboutText], SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    _about.textAlignment = NSTextAlignmentCenter;
    _name.frame = CGRectMake(SGRGrid * 2, CGRectGetMaxY(_screen.frame) + 12, width, 26);
    _byline.frame = CGRectMake(SGRGrid * 2, CGRectGetMaxY(_name.frame) + 2, width, 18);
    _about.frame = CGRectMake(SGRGrid * 2, CGRectGetMaxY(_byline.frame) + 6, width, 36);

    _heart = [UIButton buttonWithType:UIButtonTypeSystem];
    [_heart setImage:[UIImage systemImageNamed:@"heart"] forState:UIControlStateNormal];
    [_heart addTarget:self action:@selector(toggleFavourite) forControlEvents:UIControlEventTouchUpInside];
    _action = [UIButton buttonWithType:UIButtonTypeSystem];
    [_action setTitle:@"Open" forState:UIControlStateNormal];
    [_action addTarget:self action:@selector(act) forControlEvents:UIControlEventTouchUpInside];
    _heart.frame = CGRectMake(CGRectGetMidX(head.bounds) - 70, CGRectGetMaxY(_about.frame) + 6, 60, 32);
    _action.frame = CGRectMake(CGRectGetMidX(head.bounds) + 10, CGRectGetMaxY(_about.frame) + 6, 60, 32);
    [head addSubview:_name];
    [head addSubview:_byline];
    [head addSubview:_about];
    [head addSubview:_heart];
    [head addSubview:_action];
    self.tableView.tableHeaderView = head;
    [self fillHeart];
}

- (NSString *)byline { return [NSString stringWithFormat:@"by %@ · %ld hearts", _item.author, (long)_item.hearts]; }
- (NSString *)handle { return _item.handle; }
- (NSString *)bylineText { return [self byline]; }
- (NSString *)aboutText {
    return [NSString stringWithFormat:@"A %@ shared for Spour. Everything on this page is bundled with the app; nothing is fetched.",
            [SGHubKindName(_item.kind) lowercaseString]];
}
- (NSString *)known { return @"Bundled"; }
- (NSString *)problem { return nil; }
- (NSString *)noteText { return nil; }
- (NSString *)gpuText { return nil; }
- (NSString *)statusText { return @"On this iPhone"; }
- (BOOL)adjustable { return NO; }
- (BOOL)removable { return NO; }
- (BOOL)reportable { return YES; }

- (NSArray<NSString *> *)actionRows { return @[ @"Open", @"Share", @"Report" ]; }
- (NSString *)titleOfAction:(NSString *)action { return action; }

- (void)fillHeart {
    BOOL hearted = [[NSUserDefaults.standardUserDefaults arrayForKey:@"spotifyglass.hub.hearts"] containsObject:_item.key];
    [_heart setImage:[UIImage systemImageNamed:hearted ? @"heart.fill" : @"heart"] forState:UIControlStateNormal];
    _heart.tintColor = hearted ? SGRAccent() : SGRSecondary();
}
- (void)fillAction { }
- (void)update { }
- (NSString *)lockScreenKey { return _item.key; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return section == 0 ? 5 : 3; }

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return 48;
}

- (NSString *)phonesValue:(NSInteger)row {
    switch (row) {
        case 0: return SGHubKindName(_item.kind);
        case 1: return _item.handle;
        case 2: return [NSString stringWithFormat:@"%ld", (long)_item.phones];
        case 3: return [NSString stringWithFormat:@"%ld", (long)_item.hearts];
        case 4: return _item.published ? [NSDateFormatter localizedStringFromDate:_item.published dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterNoStyle] : @"-";
    }
    return @"";
}

- (NSString *)phonesLabel:(NSInteger)row {
    switch (row) {
        case 0: return @"Kind";
        case 1: return @"Maker";
        case 2: return @"Phones";
        case 3: return @"Hearts";
        case 4: return @"Published";
    }
    return @"";
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"pair";
    SGHubPairCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[SGHubPairCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
    if (indexPath.section == 0) {
        cell.label.text = [self phonesLabel:indexPath.row];
        cell.value.text = [self phonesValue:indexPath.row];
    } else {
        cell.label.text = [self actionRows][indexPath.row];
        cell.value.text = @"";
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath {
    return indexPath.section == 1;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    NSString *action = [self actionRows][indexPath.row];
    if ([action isEqualToString:@"Share"]) [self share:nil];
    else if ([action isEqualToString:@"Report"]) [self reportFrom:nil];
    else [self act];
}

- (void)toggleFavourite {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableArray *hearts = [[defaults arrayForKey:@"spotifyglass.hub.hearts"] mutableCopy] ?: [NSMutableArray array];
    if ([hearts containsObject:_item.key]) [hearts removeObject:_item.key];
    else [hearts addObject:_item.key];
    [defaults setObject:hearts forKey:@"spotifyglass.hub.hearts"];
    [self fillHeart];
}

- (void)act {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:_item.name message:@"Bundled content: there is no store to get it from yet." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)share:(id)sender {
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[ [NSString stringWithFormat:@"%@ by %@, on Spour", _item.name, _item.author] ] applicationActivities:nil];
    [self presentViewController:share animated:YES completion:nil];
}

- (void)reportFrom:(id)sender {
    [self openURL:SGHubSiteURL];
}

- (void)openMaker {
    SGShowPage(self, [[SGHubMaker alloc] initWithHandle:_item.handle name:_item.author]);
}

- (void)openURL:(NSString *)url {
    NSURL *URL = [NSURL URLWithString:url];
    if (URL) [UIApplication.sharedApplication openURL:URL options:@{} completionHandler:nil];
}

- (void)close { [self.navigationController popViewControllerAnimated:YES]; }

@end

#pragma mark - maker

@implementation SGHubMaker {
    NSString *_handle;
    NSString *_name;
    NSString *_order;
    NSArray<SGHubItem *> *_items;
    UIView *_head;
    UIButton *_sort;
}

- (instancetype)initWithHandle:(NSString *)handle name:(NSString *)name {
    self = [super initWithStyle:UITableViewStylePlain];
    if (!self) return nil;
    _handle = [handle copy];
    _name = [name copy];
    _order = @"hearts";
    self.title = name ?: handle;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 96)];
    UILabel *letter = sgHubLabel(_name.length ? [_name substringToIndex:1].uppercaseString : @"?", [UIFont systemFontOfSize:26 weight:UIFontWeightBold], SGRPrimary());
    letter.textAlignment = NSTextAlignmentCenter;
    letter.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.3];
    letter.layer.cornerRadius = 32;
    letter.layer.masksToBounds = YES;
    letter.frame = CGRectMake(SGRGrid * 2, 12, 64, 64);
    UILabel *name = sgHubLabel(_name ?: _handle, SGRFont(UIFontTextStyleTitle3, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    name.frame = CGRectMake(CGRectGetMaxX(letter.frame) + 12, 22, 220, 24);
    UILabel *line = sgHubLabel([self lineText], SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    line.frame = CGRectMake(CGRectGetMaxX(letter.frame) + 12, 48, 220, 18);
    _sort = [UIButton buttonWithType:UIButtonTypeSystem];
    [_sort setTitle:@"Hearts" forState:UIControlStateNormal];
    [_sort addTarget:self action:@selector(pickOrder:) forControlEvents:UIControlEventTouchUpInside];
    _sort.frame = CGRectMake(CGRectGetWidth(_head.bounds) - 90, 24, 74, 32);
    for (UIView *view in @[ letter, name, line, _sort ]) [_head addSubview:view];
    self.tableView.tableHeaderView = _head;
    [self load];
}

- (NSString *)shownName { return _name ?: _handle; }
- (NSString *)lineText {
    return [NSString stringWithFormat:@"@%@ · %ld shared", _handle, (long)_items.count];
}
- (NSString *)nothingMessage { return @"Nothing shared by this maker yet."; }

- (void)load {
    NSMutableArray *items = [NSMutableArray array];
    for (SGHubItem *item in SGHubLocalMakers(_order)) {
        if ([item.handle caseInsensitiveCompare:_handle] == NSOrderedSame) [items addObject:item];
    }
    if (items.count == 0) items = [SGHubLocalMakers(_order) mutableCopy];
    _items = items;
    [self.tableView reloadData];
}

- (void)pickOrder:(UIButton *)button {
    _order = [_order isEqualToString:@"hearts"] ? @"new" : @"hearts";
    [button setTitle:[_order isEqualToString:@"hearts"] ? @"Hearts" : @"New" forState:UIControlStateNormal];
    [self load];
}

- (void)share:(id)sender {
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[ [NSString stringWithFormat:@"@%@ on Spour", _handle] ] applicationActivities:nil];
    [self presentViewController:share animated:YES completion:nil];
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _items.count; }
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath { return 48; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"maker";
    SGHubPairCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[SGHubPairCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
    SGHubItem *item = _items[indexPath.row];
    cell.label.text = item.name;
    cell.value.text = SGHubKindName(item.kind);
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SGShowPage(self, [[SGHubDetail alloc] initWithItem:_items[indexPath.row]]);
}

@end

#pragma mark - search

@implementation SGHubSearch {
    UISearchBar *_field;
    NSArray<SGHubItem *> *_items;
    NSString *_query;
    NSInteger _asked;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Search the Hub";
    _field = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 52)];
    _field.placeholder = @"Looks, shaders, styles, people";
    _field.delegate = (id<UISearchBarDelegate>)self;
    self.tableView.tableHeaderView = _field;
    [self ask];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text {
    _query = [text copy];
    [self ask];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
    _asked++;
    [self ask];
}

- (void)ask {
    NSString *query = [_query stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
    NSMutableArray *items = [NSMutableArray array];
    for (SGHubItem *item in SGHubFetch(@"looks", nil)) {
        if (query.length == 0 || [item.name.lowercaseString containsString:query] ||
            [item.author.lowercaseString containsString:query] ||
            [SGHubKindName(item.kind).lowercaseString containsString:query]) {
            [items addObject:item];
        }
    }
    _items = items;
    [self fillRows];
}

- (void)load { [self ask]; }
- (void)fillRows { [self.tableView reloadData]; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _items.count; }
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath { return 48; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"search";
    SGHubPairCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[SGHubPairCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
    SGHubItem *item = _items[indexPath.row];
    cell.label.text = item.name;
    cell.value.text = [NSString stringWithFormat:@"%@ · %@", SGHubKindName(item.kind), item.author];
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath { return YES; }

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SGShowPage(self, [[SGHubDetail alloc] initWithItem:_items[indexPath.row]]);
}

- (void)openKind:(NSInteger)kind {
    SGShowPage(self, [SGHubLooksBrowse new]);
}

@end

#pragma mark - looks

@implementation SGHubLooksBrowse {
    UISegmentedControl *_kinds;
    UISearchBar *_field;
    NSString *_sortName;
    NSArray<SGHubItem *> *_looks;
    BOOL _loading;
    NSError *_error;
}

- (instancetype)init {
    self = [super initWithStyle:UITableViewStylePlain];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    if (!self.title) self.title = @"Looks";
    NSMutableArray *names = [NSMutableArray arrayWithObject:@"All"];
    for (SGHubKind kind = SGHubKindLook; kind <= SGHubKindFont; kind++) [names addObject:SGHubKindName(kind)];
    _kinds = [[UISegmentedControl alloc] initWithItems:names];
    _kinds.selectedSegmentIndex = 0;
    [_kinds addTarget:self action:@selector(kindPicked) forControlEvents:UIControlEventValueChanged];
    _field = [[UISearchBar alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 48)];
    _field.placeholder = @"Filter";
    _field.delegate = (id<UISearchBarDelegate>)self;
    UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 100)];
    _kinds.frame = CGRectMake(SGRGrid * 2, 4, CGRectGetWidth(head.bounds) - SGRGrid * 4, 32);
    _field.frame = CGRectMake(0, 44, CGRectGetWidth(head.bounds), 48);
    [head addSubview:_kinds];
    [head addSubview:_field];
    self.tableView.tableHeaderView = head;
    _sortName = @"Hearts";
    [self makeSortMenu];
    [self restart];
}

- (NSString *)kindName {
    return _kinds.selectedSegmentIndex == 0 ? @"All" : SGHubKindName(_kinds.selectedSegmentIndex - 1);
}

- (void)makeSortMenu {
    UIButton *sort = [UIButton buttonWithType:UIButtonTypeSystem];
    [sort setTitle:[NSString stringWithFormat:@"Sort: %@", _sortName] forState:UIControlStateNormal];
    [sort addTarget:self action:@selector(pickSort:) forControlEvents:UIControlEventTouchUpInside];
    sort.frame = CGRectMake(0, 0, 120, 30);
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:sort];
}

- (void)pickSort:(UIButton *)button {
    _sortName = [_sortName isEqualToString:@"Hearts"] ? @"New" : @"Hearts";
    [self makeSortMenu];
    [self restart];
}

- (void)kindPicked { [self restart]; }
- (void)restart { [self fetch]; }

- (void)fetch {
    _loading = YES;
    NSArray<SGHubItem *> *all = SGHubFetch(@"looks", nil);
    NSInteger picked = _kinds.selectedSegmentIndex;
    NSMutableArray *looks = [NSMutableArray array];
    for (SGHubItem *item in all) {
        if (picked != 0 && item.kind != picked - 1) continue;
        NSString *query = _field.text.lowercaseString;
        if (query.length && ![item.name.lowercaseString containsString:query]) continue;
        [looks addObject:item];
    }
    if ([_sortName isEqualToString:@"Hearts"]) {
        [looks sortUsingComparator:^NSComparisonResult(SGHubItem *a, SGHubItem *b) { return [@(b.hearts) compare:@(a.hearts)]; }];
    } else {
        [looks sortUsingComparator:^NSComparisonResult(SGHubItem *a, SGHubItem *b) {
            return [b.published ?: NSDate.distantPast compare:a.published ?: NSDate.distantPast];
        }];
    }
    _looks = looks;
    _loading = NO;
    [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text { [self fetch]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar { [searchBar resignFirstResponder]; }

- (NSInteger)columns { return 3; }
- (NSInteger)gridRows { return _looks.count ? (NSInteger)((_looks.count + [self columns] - 1) / [self columns]) : 0; }
- (NSArray<SGHubItem *> *)looksAtRow:(NSInteger)row {
    NSInteger columns = [self columns];
    NSInteger from = row * columns;
    NSInteger to = MIN((NSInteger)_looks.count, from + columns);
    if (from >= to) return @[];
    return [_looks subarrayWithRange:NSMakeRange(from, to - from)];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return [self gridRows]; }
- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = (CGRectGetWidth(tableView.bounds) - SGRGrid * 4) / [self columns];
    return [SGHubLookTile heightForWidth:width] + 8;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"grid";
    SGHubLookGridCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[SGHubLookGridCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
    cell.opened = ^(SGHubItem *look) { SGShowPage(self, [[SGHubLookPageController alloc] initWithLook:look]); };
    [cell showLooks:[self looksAtRow:indexPath.row] columns:[self columns]];
    return cell;
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath { return NO; }

@end

@implementation SGHubLookGridCell {
    NSArray<SGHubLookTile *> *_tiles;
    NSInteger _columns;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    return self;
}

- (void)showLooks:(NSArray<SGHubItem *> *)looks columns:(NSInteger)columns {
    for (SGHubLookTile *tile in _tiles) [tile removeFromSuperview];
    _columns = MAX(1, columns);
    NSMutableArray *tiles = [NSMutableArray array];
    for (SGHubItem *look in looks) {
        SGHubLookTile *tile = [SGHubLookTile new];
        tile.look = look;
        __weak typeof(self) weak = self;
        tile.opened = ^(SGHubItem *item) { if (weak.opened) weak.opened(item); };
        [self.contentView addSubview:tile];
        [tiles addObject:tile];
    }
    _tiles = tiles;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = (CGRectGetWidth(self.contentView.bounds) - SGRGrid * 4) / _columns;
    CGFloat height = [SGHubLookTile heightForWidth:width];
    NSInteger index = 0;
    for (SGHubLookTile *tile in _tiles) {
        tile.frame = CGRectMake(SGRGrid * 2 + index * (width + SGRGrid), 4, width, height);
        index++;
    }
}

@end

#pragma mark - one look

@implementation SGHubLookPageController {
    SGHubItem *_look;
    SGHubLiveScreen *_screen;
    UILabel *_name;
    UILabel *_kind;
    UIButton *_heart;
    BOOL _hearting;
}

- (instancetype)initWithLook:(SGHubItem *)look {
    self = [super initWithStyle:UITableViewStylePlain];
    if (!self) return nil;
    _look = look;
    self.title = look.name;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 340)];
    CGFloat phoneWidth = MIN(CGRectGetWidth(head.bounds) * 0.5, 170);
    _screen = [[SGHubLiveScreen alloc] initWithItem:_look size:CGSizeMake(phoneWidth, phoneWidth * 1.9)];
    _screen.center = CGPointMake(CGRectGetMidX(head.bounds), 8 + CGRectGetHeight(_screen.bounds) / 2);
    [head addSubview:_screen];

    _name = sgHubLabel(_look.name, SGRFont(UIFontTextStyleTitle2, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _name.textAlignment = NSTextAlignmentCenter;
    _kind = sgHubLabel([NSString stringWithFormat:@"%@ · %@", SGHubKindName(_look.kind), _look.author], SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    _kind.textAlignment = NSTextAlignmentCenter;
    _name.frame = CGRectMake(SGRGrid * 2, CGRectGetMaxY(_screen.frame) + 12, CGRectGetWidth(head.bounds) - SGRGrid * 4, 30);
    _kind.frame = CGRectMake(SGRGrid * 2, CGRectGetMaxY(_name.frame) + 2, CGRectGetWidth(head.bounds) - SGRGrid * 4, 18);

    UIStackView *buttons = [[UIStackView alloc] initWithFrame:CGRectMake(SGRGrid * 2, CGRectGetMaxY(_kind.frame) + 12, CGRectGetWidth(head.bounds) - SGRGrid * 4, 40)];
    buttons.distribution = UIStackViewDistributionFillEqually;
    buttons.spacing = SGRGrid;
    _heart = [UIButton buttonWithType:UIButtonTypeSystem];
    [_heart setTitle:@"Heart" forState:UIControlStateNormal];
    [_heart addTarget:self action:@selector(heartTapped) forControlEvents:UIControlEventTouchUpInside];
    UIButton *use = [UIButton buttonWithType:UIButtonTypeSystem];
    [use setTitle:@"Use" forState:UIControlStateNormal];
    [use addTarget:self action:@selector(useTapped) forControlEvents:UIControlEventTouchUpInside];
    UIButton *open = [UIButton buttonWithType:UIButtonTypeSystem];
    [open setTitle:@"Open on chroma.pw" forState:UIControlStateNormal];
    [open addTarget:self action:@selector(openTapped) forControlEvents:UIControlEventTouchUpInside];
    for (UIButton *button in @[ _heart, use, open ]) {
        button.titleLabel.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
        [buttons addArrangedSubview:button];
    }
    [head addSubview:_name];
    [head addSubview:_kind];
    [head addSubview:buttons];
    self.tableView.tableHeaderView = head;
    [self refresh];
}

- (BOOL)inUse { return NO; }

- (void)refresh {
    BOOL hearted = [[NSUserDefaults.standardUserDefaults arrayForKey:@"spotifyglass.hub.hearts"] containsObject:_look.key];
    [_heart setTitle:hearted ? @"Hearted" : @"Heart" forState:UIControlStateNormal];
    _heart.tintColor = hearted ? SGRAccent() : SGRSecondary();
}

- (void)heartTapped {
    if (_hearting) return;
    _hearting = YES;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableArray *hearts = [[defaults arrayForKey:@"spotifyglass.hub.hearts"] mutableCopy] ?: [NSMutableArray array];
    if ([hearts containsObject:_look.key]) [hearts removeObject:_look.key];
    else [hearts addObject:_look.key];
    [defaults setObject:hearts forKey:@"spotifyglass.hub.hearts"];
    _hearting = NO;
    [self refresh];
}

- (void)useTapped {
    [NSUserDefaults.standardUserDefaults setObject:@[ _look.key ] forKey:@"spotifyglass.hub.inUse"];
    [self refresh];
}

- (void)openTapped {
    NSURL *url = [NSURL URLWithString:SGHubSiteURL];
    if (url) [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}

@end

#pragma mark - releases

@implementation SGHubReleasesController {
    NSString *_version;
    NSArray<NSString *> *_sections;
    UISegmentedControl *_channel;
}

- (instancetype)initWithVersion:(NSString *)version {
    self = [super initWithStyle:UITableViewStylePlain];
    if (!self) return nil;
    _version = [version copy];
    self.title = @"Release notes";
    _sections = SGHubReleaseNotes();
    return self;
}

- (void)build { _sections = SGHubReleaseNotes(); [self.tableView reloadData]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.estimatedRowHeight = 64;
    self.tableView.rowHeight = UITableViewAutomaticDimension;
    UIView *head = [[UIView alloc] initWithFrame:CGRectMake(0, 0, CGRectGetWidth(self.view.bounds), 84)];
    UILabel *title = sgHubLabel([NSString stringWithFormat:@"Spour %@", _version ?: @""], SGRFont(UIFontTextStyleTitle2, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    title.frame = CGRectMake(SGRGrid * 2, 8, CGRectGetWidth(head.bounds) - SGRGrid * 4, 30);
    _channel = [[UISegmentedControl alloc] initWithItems:@[ @"Stable", @"Beta" ]];
    _channel.frame = CGRectMake(SGRGrid * 2, 44, 180, 30);
    [_channel addTarget:self action:@selector(channelChanged) forControlEvents:UIControlEventValueChanged];
    [head addSubview:title];
    [head addSubview:_channel];
    self.tableView.tableHeaderView = head;
}

- (void)channelChanged { }

- (NSInteger)topSections { return 1; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return [self topSections]; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _sections.count; }

- (NSString *)releaseSectionAt:(NSInteger)index { return index < (NSInteger)_sections.count ? _sections[index] : nil; }

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath { return UITableViewAutomaticDimension; }
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return CGFLOAT_MIN; }
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section { return 24; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *identifier = @"note";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
        cell.backgroundColor = UIColor.clearColor;
        cell.textLabel.textColor = SGRPrimary();
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    cell.textLabel.text = [NSString stringWithFormat:@"•  %@", _sections[indexPath.row]];
    return cell;
}

@end
