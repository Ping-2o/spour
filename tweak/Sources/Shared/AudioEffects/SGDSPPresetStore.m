// The preset store, a preset's page and the headphones' list (SGDSPPresetStore.h). They read and write
// the presets through SGDSPPresets.h only, so what they show is always the model's current state.
#import "Core/SGCore.h"
#import <CommonCrypto/CommonDigest.h>
#import "Settings/SGPageStyle.h"
#import "AudioEffectsPage.h"
#import "SGDSPPresetViews.h"
#import "SGDSPPresetStore.h"

static void alert(UIViewController *owner, NSString *title, NSString *message) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [owner presentViewController:sheet animated:YES completion:nil];
}

// The title of a row that opens a page, its value and a chevron as Settings draws them.
static UITableViewCell *linkCell(UITableView *table, NSString *title, NSString *value, BOOL destructive) {
    UITableViewCell *cell = SGDequeueCell(table, destructive ? @"destructive" : @"link");
    SGFillCell(cell, title, nil, destructive ? SGRed() : nil, nil);
    if (value.length) {
        UILabel *label = [UILabel new];
        label.font = SGTitleFont();
        label.textColor = SGGrey();
        label.text = value;
        [label sizeToFit];
        cell.accessoryView = label;
    } else {
        cell.accessoryView = SGSymbolView(@"chevron.right", 13, UIImageSymbolWeightSemibold, 16);
    }
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    return cell;
}

NSString *SGDSPPresetSummaryText(void) {
    if (!SGDSPSwitch(SGKeyDSP)) return @"Off";
    NSDictionary *match = SGDSPMatchingPreset();
    return match ? SGDSPPresetName(match) : @"Custom";
}

#pragma mark - the store

@interface SGDSPPresetStore () <UISearchBarDelegate>
@end

@implementation SGDSPPresetStore {
    SGDSPPresetKind _tab;
    NSString *_query;
    UISearchBar *_search;
    UISegmentedControl *_filter;
    NSArray<SGDSPStorePart *> *_parts;
}

- (instancetype)initWithTab:(SGDSPPresetKind)tab {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    _tab = tab;
    self.title = tab == SGDSPPresetKindMine ? @"My presets" : @"Browse presets";
    return self;
}

- (void)setStartingQuery:(NSString *)query {
    _query = [query copy];
    _search.text = query;
    [self regroup];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _search = [UISearchBar new];
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.placeholder = _tab == SGDSPPresetKindMine ? @"Search my presets" : @"Search presets";
    _search.delegate = self;
    _search.tintColor = SGGreen();
    _search.text = _query;
    self.tableView.tableHeaderView = _search;

    _filter = [[UISegmentedControl alloc] initWithItems:@[@"All", @"Mine", @"Community"]];
    _filter.selectedSegmentIndex = _tab;
    [_filter addTarget:self action:@selector(filterChanged) forControlEvents:UIControlEventValueChanged];
    [self regroup];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self regroup];
}

- (void)regroup {
    NSArray<SGDSPStorePart *> *all = SGDSPPresetParts(_query);
    NSMutableArray<SGDSPStorePart *> *shown = [NSMutableArray array];
    if (_tab == SGDSPPresetKindCurated) {
        [shown addObjectsFromArray:all];
    } else {
        for (SGDSPStorePart *part in all) if (part.kind == _tab) [shown addObject:part];
    }
    _parts = shown;
    [self.tableView reloadData];
}

- (void)filterChanged {
    _tab = (SGDSPPresetKind)_filter.selectedSegmentIndex;
    self.title = _tab == SGDSPPresetKindMine ? @"My presets" : _tab == SGDSPPresetKindCommunity ? @"Community presets" : @"Browse presets";
    [self regroup];
}

- (void)searchBar:(UISearchBar *)search textDidChange:(NSString *)text {
    _query = [text copy];
    [self regroup];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)search {
    [search resignFirstResponder];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return (NSInteger)_parts.count + 1;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return 1;
    return 1;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    if (section == 0) return nil;
    return SGSectionHeader(table, _parts[(NSUInteger)section - 1].title);
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return section == 0 ? CGFLOAT_MIN : UITableViewAutomaticDimension;
}

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    if (section == 0) return nil;
    return @"Tap a preset to open it.";
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return path.section == 0 ? 44 : 96;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section == 0) {
        UITableViewCell *cell = SGDequeueCell(table, @"filter");
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        _filter.frame = CGRectMake(16, 0, cell.contentView.bounds.size.width - 32, 32);
        _filter.autoresizingMask = UIViewAutoresizingFlexibleWidth;
        [cell.contentView addSubview:_filter];
        return cell;
    }
    SGDSPStorePart *part = _parts[(NSUInteger)path.section - 1];
    SGDSPPresetsCell *cell = [table dequeueReusableCellWithIdentifier:@"strip"];
    if (!cell) {
        cell = [[SGDSPPresetsCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"strip"];
        cell.backgroundColor = UIColor.clearColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    SGDSPPresetStrip *strip = [[SGDSPPresetStrip alloc] initWithPresets:part.presets];
    __weak typeof(self) weakSelf = self;
    strip.pick = ^(NSDictionary *preset) {
        SGDSPMyPreset *page = [[SGDSPMyPreset alloc] initWithID:SGDSPPresetID(preset)];
        [weakSelf.navigationController pushViewController:page animated:YES];
    };
    [cell.contentView.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    [cell.contentView addSubview:strip];
    cell.strip = strip;
    [strip showMatch];
    return cell;
}

@end

#pragma mark - one preset

enum {
    SGDSPPresetRowApply,
    SGDSPPresetRowCount,
};

enum {
    SGDSPPresetEditRename,
    SGDSPPresetEditUpdate,
    SGDSPPresetEditPublish,
    SGDSPPresetEditDelete,
    SGDSPPresetEditCount,
};

@implementation SGDSPMyPreset {
    NSString *_identifier;
    NSDictionary *_preset;
}

- (instancetype)initWithID:(NSString *)identifier {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    _identifier = [identifier copy];
    return self;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _preset = SGDSPPresetWithID(_identifier);
    self.title = _preset ? SGDSPPresetName(_preset) : @"Preset";
    [self buildScreen];
    [self.tableView reloadData];
}

// The preset's curve on a small screen over the list, lit when it is the one playing.
- (void)buildScreen {
    CGFloat width = self.tableView.bounds.size.width;
    if (!_preset || width <= 0) return;
    SGDSPScreenView *screen = [[SGDSPScreenView alloc] initWithFrame:CGRectMake(0, 0, width, 132)];
    screen.contentMode = UIViewContentModeRedraw;
    NSMutableData *levels = [NSMutableData data];
    for (NSNumber *gain in SGDSPPresetGains(_preset)) {
        double value = gain.doubleValue;
        [levels appendBytes:&value length:sizeof value];
    }
    NSString *identifier = SGDSPPresetID(_preset);
    [screen show:SGDSPPresetName(_preset) levels:levels];
    [screen setLit:[identifier isEqualToString:SGDSPPresetID(SGDSPMatchingPreset())]];
    self.tableView.tableHeaderView = screen;
}

// The Liveprog script the preset names, if it has one.
- (NSString *)scriptName {
    id name = _preset[@"values"][SGKeyDSPLiveprogFile];
    return [name isKindOfClass:NSString.class] && [name length] ? name : nil;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (BOOL)editable {
    return _preset && !SGDSPPresetIsOfficial(_preset);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return 3;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return SGDSPPresetRowCount;
    if (section == 1) return [self scriptName] ? 5 : 4;
    return [self editable] ? SGDSPPresetEditCount : 1;
}

- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"About this preset" : section == 2 ? @"Preset" : nil;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section == 0) {
        UITableViewCell *cell = SGDequeueCell(table, @"action");
        SGFillCell(cell, @"Apply preset", SGDSPPresetSummary(_preset), nil, @"checkmark");
        cell.accessoryView = SGSymbolView(@"chevron.right", 13, UIImageSymbolWeightSemibold, 16);
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
        return cell;
    }
    if (path.section == 1) {
        if (path.row == 4) return linkCell(table, @"Script", [self scriptName], NO);
        NSArray<NSString *> *titles = @[@"Name", @"By", @"Effects", @"Likes"];
        NSArray<NSString *> *values = @[
            SGDSPPresetName(_preset), SGDSPPresetAuthor(_preset).length ? SGDSPPresetAuthor(_preset) : @"spoti.pw",
            SGDSPPresetEffectsText(_preset), [NSString stringWithFormat:@"%ld", (long)SGDSPPresetLikes(_preset)],
        ];
        UITableViewCell *cell = SGDequeueCell(table, @"about");
        SGFillCell(cell, titles[(NSUInteger)path.row], values[(NSUInteger)path.row], nil, nil);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (![self editable]) {
        UITableViewCell *cell = SGDequeueCell(table, @"official");
        SGFillCell(cell, @"From the library", @"Built-in presets cannot be changed.", SGGrey(), nil);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    NSArray<NSString *> *titles = @[@"Rename", @"Update with current settings", SGDSPPresetIsCommunity(_preset) ? @"Unpublish" : @"Publish to community", @"Delete preset"];
    UITableViewCell *cell = linkCell(table, titles[(NSUInteger)path.row], nil, path.row == SGDSPPresetEditDelete);
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.section == 0) {
        NSString *error = nil;
        if (!SGDSPApplyPreset(_preset, &error)) alert(self, @"The preset could not be applied.", error);
        return;
    }
    if (path.section == 1 && path.row == 4) {
        NSString *name = [self scriptName];
        if (name) [self.navigationController pushViewController:[[SGDSPScriptPage alloc] initWithHash:@"" name:name] animated:YES];
        return;
    }
    if (path.section != 2 || ![self editable]) return;
    switch (path.row) {
        case SGDSPPresetEditRename: [self rename]; break;
        case SGDSPPresetEditUpdate: [self update]; break;
        case SGDSPPresetEditPublish: [self publish]; break;
        case SGDSPPresetEditDelete: [self confirmDelete]; break;
    }
}

- (BOOL)tableView:(UITableView *)table shouldHighlightRowAtIndexPath:(NSIndexPath *)path {
    if (path.section == 0) return YES;
    if (path.section == 1) return path.row == 4 && [self scriptName] != nil;
    return [self editable];
}

- (void)rename {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Rename preset" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [sheet addTextFieldWithConfigurationHandler:^(UITextField *field) { field.text = SGDSPPresetName(self->_preset); }];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Rename" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *name = sheet.textFields.firstObject.text;
        if (!name.length) return;
        SGDSPUpdatePreset(self->_identifier, @{@"name": name});
        self->_preset = SGDSPPresetWithID(self->_identifier);
        self.title = name;
        [self.tableView reloadData];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)update {
    NSDictionary *current = SGDSPCurrentPreset(SGDSPPresetName(_preset));
    SGDSPUpdatePreset(_identifier, @{@"values": current[@"values"] ?: @{}});
    _preset = SGDSPPresetWithID(_identifier);
    [self.tableView reloadData];
}

- (void)publish {
    SGDSPUpdatePreset(_identifier, @{@"community": @(!SGDSPPresetIsCommunity(_preset))});
    _preset = SGDSPPresetWithID(_identifier);
    [self.tableView reloadData];
}

- (void)confirmDelete {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Delete preset?" message:@"It leaves the community too, with its likes." preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        SGDSPDeletePreset(self->_identifier);
        [self.navigationController popViewControllerAnimated:YES];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

@end

#pragma mark - headphones

@interface SGDSPHeadphoneList () <UISearchBarDelegate>
@end

@implementation SGDSPHeadphoneList {
    UISearchBar *_search;
    NSArray<NSDictionary *> *_shown;
    NSString *_query;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Headphone correction";
    _search = [UISearchBar new];
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.placeholder = @"Search headphones";
    _search.delegate = self;
    _search.tintColor = SGGreen();
    self.tableView.tableHeaderView = _search;
    [self filter];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self filter];
}

- (void)filter {
    NSMutableArray<NSDictionary *> *shown = [NSMutableArray array];
    for (NSDictionary *correction in SGDSPHeadphoneCorrections()) {
        if (!_query.length || [correction[@"name"] rangeOfString:_query options:NSCaseInsensitiveSearch].location != NSNotFound) {
            [shown addObject:correction];
        }
    }
    _shown = shown;
    [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)search textDidChange:(NSString *)text {
    _query = [text copy];
    [self filter];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)search {
    [search resignFirstResponder];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return 2;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return MAX((NSInteger)_shown.count, 1);
    return 0;
}

- (NSString *)tableView:(UITableView *)table titleForFooterInSection:(NSInteger)section {
    if (section != 0) return nil;
    return @"AutoEq's GraphicEQ files, one per headphone, kept in the Headphones library. A correction sets the Graphic EQ and turns it on.";
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = SGDequeueCell(table, @"headphone");
    if (!_shown.count) {
        SGFillCell(cell, @"No headphones match", @"Add AutoEq GraphicEQ files to the Headphones library.", SGGrey(), nil);
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.accessoryView = nil;
        return cell;
    }
    NSDictionary *correction = _shown[(NSUInteger)path.row];
    NSString *measuredBy = correction[@"measuredBy"];
    SGFillCell(cell, correction[@"name"], measuredBy.length ? [NSString stringWithFormat:@"measured by %@", measuredBy] : nil, nil, nil);
    cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    if ([correction[@"name"] isEqualToString:SGDSPHeadphoneChosen()]) {
        UIImageView *tick = SGSymbolView(@"checkmark", 13, UIImageSymbolWeightSemibold, 16);
        tick.tintColor = SGGreen();
        cell.accessoryView = tick;
    } else {
        cell.accessoryView = nil;
    }
    return cell;
}

- (BOOL)tableView:(UITableView *)table shouldHighlightRowAtIndexPath:(NSIndexPath *)path {
    return _shown.count > 0;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (!_shown.count) return;
    if (!SGDSPChooseHeadphone(_shown[(NSUInteger)path.row])) alert(self, @"Could not get the correction", @"chroma.pw sent something that is not one.");
    [table reloadSections:[NSIndexSet indexSetWithIndex:0] withRowAnimation:UITableViewRowAnimationNone];
}

@end

#pragma mark - a script

@implementation SGDSPScriptPage {
    NSString *_sha256;
    NSString *_name;
    UITextView *_text;
    NSString *_error;
    BOOL _loading;
    BOOL _loaded;
}

- (instancetype)initWithHash:(NSString *)sha256 name:(NSString *)name {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    _sha256 = [sha256 copy];
    _name = [name copy];
    self.title = name;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _text = [UITextView new];
    _text.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    _text.textColor = UIColor.whiteColor;
    _text.backgroundColor = UIColor.clearColor;
    _text.editable = NO;
    _text.textContainerInset = UIEdgeInsetsMake(12, 16, 12, 16);
    _text.textContainer.lineFragmentPadding = 0;
    _text.accessibilityLabel = _name;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (!_loaded && !_loading) [self load];
}

// The file from the Liveprog library, its SHA-256 checked when the caller knows one.
- (void)load {
    _loading = YES;
    NSString *path = [SGDSPLibraryDirectory(SGDSPFileLiveprog) stringByAppendingPathComponent:_name ?: @""];
    NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (!text.length) {
        _error = @"The script could not be read.";
    } else if (_sha256.length) {
        NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
        unsigned char digest[CC_SHA256_DIGEST_LENGTH];
        CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
        NSMutableString *hex = [NSMutableString string];
        for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", digest[i]];
        if ([hex caseInsensitiveCompare:_sha256] != NSOrderedSame) _error = @"The script didn't arrive intact. Try again.";
    }
    _text.text = text;
    _loading = NO;
    _loaded = YES;
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return 2;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (_error ? 1 : 0) : 1;
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return path.section == 1 ? 360 : UITableViewAutomaticDimension;
}

- (NSString *)tableView:(UITableView *)table titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? _name : nil;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section == 0) {
        UITableViewCell *cell = SGDequeueCell(table, @"error");
        SGFillCell(cell, @"Could not load the script", _error, SGRed(), @"exclamationmark.triangle.fill");
        UIListContentConfiguration *content = (UIListContentConfiguration *)cell.contentConfiguration;
        content.secondaryTextProperties.color = SGRed();
        cell.contentConfiguration = content;
        return cell;
    }
    UITableViewCell *cell = SGDequeueCell(table, @"text");
    cell.backgroundColor = SGCardBackground();
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    _text.frame = cell.contentView.bounds;
    _text.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [cell.contentView addSubview:_text];
    return cell;
}

- (BOOL)tableView:(UITableView *)table shouldHighlightRowAtIndexPath:(NSIndexPath *)path {
    return NO;
}

@end
