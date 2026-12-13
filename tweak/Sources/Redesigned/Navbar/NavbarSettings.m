// The Navbar page and the tab editor it opens. Ported from Chroma's SGRNavbarPage
// (01-core-dylib-members.md): the bar's tabs in order, each renamed and given an icon on its own
// page (TabEditor.h), the bar's switches, and a reset that gives Spotify its bar back. The list
// keeps the redesign's entries in "spotifyglass.redesign.navbar.layout" (NavbarLayout.m).
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Navbar.h"
#import "TabEditor.h"
#import "BarEditor.h"
#import "TabBarPreview.h"
#import "Shared/Navigation/Links.h"

typedef NS_ENUM(NSInteger, SGRNavbarSection) {
    SGRNavbarSectionSwitch,
    SGRNavbarSectionTabs,
    SGRNavbarSectionAdd,
    SGRNavbarSectionReset,
    SGRNavbarSectionCount,
};

// The kinds of row the Switch section holds.
typedef NS_ENUM(NSInteger, SGRNavbarSwitchRow) {
    SGRNavbarSwitchCustom,
    SGRNavbarSwitchSymbols,
    SGRNavbarSwitchLabels,
    SGRNavbarSwitchSeparate,
    SGRNavbarSwitchFade,
    SGRNavbarSwitchFadeAmount,
    SGRNavbarSwitchBlur,
    SGRNavbarSwitchUnderHeight,
    SGRNavbarSwitchKeyboard,
    SGRNavbarSwitchCustomize,
    SGRNavbarSwitchCount,
};

// The tabs, in the order the bar shows them: drag to reorder, tap to show or hide, tap a tab's name
// to rename it or change its icon, ⋯ for the rest. Spotify's own tabs can only be hidden, never
// removed. Mod Settings and the welcome tour show the same editor.
@interface SGRNavbarPage : SGPage <SGSearchablePage>
@end

@implementation SGRNavbarPage {
    NSMutableArray<NSMutableDictionary *> *_entries;
    NSMutableDictionary *_adding;
    NSArray<NSString *> *_mini;
    SGRTabBarPreview *_preview;
    UISegmentedControl *_labels;
    NSArray<NSString *> *_parts;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Navbar";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.allowsSelectionDuringEditing = YES;
    self.tableView.editing = YES;
    _entries = SGRNavbarEntries();
    _parts = @[];
    _mini = @[];
    [self readParts];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)readParts {
    // The mini player's parts belong to the capsule slice; the page shows the tabs meanwhile.
    _parts = @[];
}

- (NSInteger)sectionOf:(NSInteger)section {
    return section;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _entries = SGRNavbarEntries();
    if (_adding[SGRNavbarURI]) {
        NSMutableDictionary *entry = [_adding mutableCopy];
        entry[SGRNavbarID] = NSUUID.UUID.UUIDString;
        [_entries addObject:entry];
        [self save];
        _adding = nil;
    }
    [self.tableView reloadData];
    [_preview showEntries:_entries animated:NO];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGRect frame = _preview.frame;
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (fabs(frame.size.width - width) < 0.5) return;
    frame.size.width = width;
    _preview.frame = frame;
    self.tableView.tableHeaderView = _preview;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self save];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
}

#pragma mark reading and writing

- (NSArray<NSString *> *)barEntries {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSDictionary *entry in _entries) if (![entry[SGRNavbarHidden] boolValue]) [ids addObject:entry[SGRNavbarID]];
    return ids;
}

- (void)showBar:(BOOL)show {
    SGSetEnabled(SGRKeyNavbar, show);
    SGRRefreshTabBar();
}

- (void)save {
    SGRSetNavbarLayout(_entries);
    SGRRefreshTabBar();
    [_preview showEntries:_entries animated:YES];
}

- (NSString *)part:(NSInteger)index {
    return index >= 0 && index < (NSInteger)_parts.count ? _parts[(NSUInteger)index] : nil;
}

#pragma mark table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return SGRNavbarSectionCount;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    if (section == SGRNavbarSectionSwitch) return SGRNavbarSwitchCount;
    if (section == SGRNavbarSectionTabs) return (NSInteger)_entries.count;
    return 1;
}

- (NSString *)headerFor:(NSInteger)section {
    return section == SGRNavbarSectionTabs ? @"Tabs" : nil;
}

- (UIView *)headerOf:(NSInteger)section {
    NSString *title = [self headerFor:section];
    if (!title) return nil;
    UIView *header = SGSectionHeader(self.tableView, title);
    if (section == SGRNavbarSectionTabs) {
        _labels = [[UISegmentedControl alloc] initWithItems:@[@"Icons and names", @"Icons only"]];
        _labels.selectedSegmentIndex = SGFlag(SGRKeyNavbarHideLabels, YES) ? 1 : 0;
        [_labels addTarget:self action:@selector(labelsChanged:) forControlEvents:UIControlEventValueChanged];
        [_labels sizeToFit];
        _labels.frame = CGRectMake(CGRectGetWidth(header.bounds) - CGRectGetWidth(_labels.bounds) - 16, 0, CGRectGetWidth(_labels.bounds), 32);
        _labels.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
        [header addSubview:_labels];
    }
    return header;
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    return [self headerOf:section];
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    if ([self headerFor:section]) return SGSectionHeaderHeight;
    return [self tableView:table numberOfRowsInSection:section] ? SGSectionGap : CGFLOAT_MIN;
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return CGFLOAT_MIN;
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    return UITableViewAutomaticDimension;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section == SGRNavbarSectionSwitch) return [self switchCell:path.row];
    if (path.section == SGRNavbarSectionTabs) {
        SGRTabCell *cell = (SGRTabCell *)[table dequeueReusableCellWithIdentifier:@"tab"];
        if (!cell) cell = [[SGRTabCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"tab"];
        NSMutableDictionary *entry = _entries[(NSUInteger)path.row];
        __weak typeof(self) weakSelf = self;
        cell.toggled = ^{ [weakSelf toggle:entry]; };
        [cell showEntry:entry];
        cell.accessoryView = [self menuButtonForRow:path];
        return cell;
    }
    UITableViewCell *cell = SGDequeueCell(table, @"navbar");
    if (path.section == SGRNavbarSectionAdd) {
        SGFillCell(cell, @"Add a tab…", nil, nil, @"plus");
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    } else {
        SGFillCell(cell, @"Use Spotify's order", nil, nil, @"arrow.uturn.backward");
        cell.selectionStyle = UITableViewCellSelectionStyleDefault;
    }
    return cell;
}

- (UITableViewCell *)switchCell:(NSInteger)row {
    UITableViewCell *cell = SGDequeueCell(self.tableView, @"switch");
    NSString *title = nil, *subtitle = nil;
    switch ((SGRNavbarSwitchRow)row) {
        case SGRNavbarSwitchCustom: title = @"Custom navbar"; subtitle = @"Spotify's bar stays behind it"; break;
        case SGRNavbarSwitchSymbols: title = @"Apple-style icons"; subtitle = @"SF Symbols in place of Spotify's"; break;
        case SGRNavbarSwitchLabels: title = @"Tab bar labels"; subtitle = @"Icons and names, or icons only"; break;
        case SGRNavbarSwitchSeparate: title = @"Separate last tab"; subtitle = @"It stands at the end of the row"; break;
        case SGRNavbarSwitchFade: title = @"Fade under the tab bar"; break;
        case SGRNavbarSwitchFadeAmount: title = @"Fade amount"; break;
        case SGRNavbarSwitchBlur: title = @"Blur under the bar"; break;
        case SGRNavbarSwitchUnderHeight: title = @"Height under the bar"; break;
        case SGRNavbarSwitchKeyboard: title = @"Open with Keyboard"; subtitle = @"A tap on Search brings it up"; break;
        case SGRNavbarSwitchCustomize: title = @"Customize Tab Bar"; subtitle = @"Drag its tabs and the mini player"; break;
        default: break;
    }
    SGFillCell(cell, title, subtitle, nil, nil);
    cell.selectionStyle = row == SGRNavbarSwitchCustomize ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    if (row == SGRNavbarSwitchCustomize) return cell;
    if (row == SGRNavbarSwitchFadeAmount || row == SGRNavbarSwitchBlur || row == SGRNavbarSwitchUnderHeight) {
        CGFloat value = row == SGRNavbarSwitchFadeAmount ? SGInt(SGRKeyNavbarFadeAmount, 50) / 100.0
                      : row == SGRNavbarSwitchBlur ? SGInt(SGRKeyNavbarBlur, 50) / 100.0
                      : SGInt(SGRKeyNavbarUnderHeight, 50) / 100.0;
        UISlider *slider = [[UISlider alloc] initWithFrame:CGRectMake(0, 0, 140, 32)];
        slider.minimumValue = 0;
        slider.maximumValue = 1;
        slider.value = (float)value;
        slider.tag = row;
        slider.minimumTrackTintColor = SGGreen();
        [slider addTarget:self action:@selector(sliderChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = slider;
        return cell;
    }
    UISwitch *toggle = [UISwitch new];
    toggle.onTintColor = SGGreen();
    toggle.tag = row;
    toggle.on = [self switchValue:(SGRNavbarSwitchRow)row];
    [toggle addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
    cell.accessoryView = toggle;
    return cell;
}

- (BOOL)switchValue:(SGRNavbarSwitchRow)row {
    switch (row) {
        case SGRNavbarSwitchCustom: return SGEnabled(SGRKeyNavbar);
        case SGRNavbarSwitchSymbols: return SGFlag(SGRKeyNavbarSymbols, NO);
        case SGRNavbarSwitchLabels: return SGFlag(SGRKeyNavbarHideLabels, YES);
        case SGRNavbarSwitchSeparate: return SGFlag(SGRKeyNavbarSeparateLast, NO);
        case SGRNavbarSwitchFade: return SGFlag(SGRKeyNavbarFade, YES);
        case SGRNavbarSwitchKeyboard: return SGFlag(SGRKeyNavbarSearchKeyboard, NO);
        default: return NO;
    }
}

- (void)toggled:(UISwitch *)toggle {
    switch ((SGRNavbarSwitchRow)toggle.tag) {
        case SGRNavbarSwitchCustom: [self showBar:toggle.on]; break;
        case SGRNavbarSwitchSymbols: SGSetEnabled(SGRKeyNavbarSymbols, toggle.on); break;
        case SGRNavbarSwitchLabels: SGSetEnabled(SGRKeyNavbarHideLabels, toggle.on); break;
        case SGRNavbarSwitchSeparate: SGSetEnabled(SGRKeyNavbarSeparateLast, toggle.on); break;
        case SGRNavbarSwitchFade: SGSetEnabled(SGRKeyNavbarFade, toggle.on); break;
        case SGRNavbarSwitchKeyboard: SGSetEnabled(SGRKeyNavbarSearchKeyboard, toggle.on); break;
        default: break;
    }
    SGRRefreshTabBar();
}

- (void)sliderChanged:(UISlider *)slider {
    NSInteger value = (NSInteger)lroundf(slider.value * 100);
    NSString *key = slider.tag == SGRNavbarSwitchFadeAmount ? SGRKeyNavbarFadeAmount
                  : slider.tag == SGRNavbarSwitchBlur ? SGRKeyNavbarBlur : SGRKeyNavbarUnderHeight;
    SGSetInt(key, value);
    SGRRefreshTabBar();
}

- (void)labelsChanged:(UISegmentedControl *)labels {
    SGSetEnabled(SGRKeyNavbarHideLabels, labels.selectedSegmentIndex == 1);
    SGRRefreshTabBar();
}

#pragma mark rows

- (BOOL)isResetRow:(NSIndexPath *)path {
    return path.section == SGRNavbarSectionReset;
}

- (BOOL)tableView:(UITableView *)table canMoveRowAtIndexPath:(NSIndexPath *)path {
    return path.section == SGRNavbarSectionTabs;
}

- (BOOL)tableView:(UITableView *)table canEditRowAtIndexPath:(NSIndexPath *)path {
    return path.section == SGRNavbarSectionTabs;
}

// Spotify's own tabs stay on the list to be switched back on; only the mod's own can go.
- (UITableViewCellEditingStyle)tableView:(UITableView *)table editingStyleForRowAtIndexPath:(NSIndexPath *)path {
    if (path.section != SGRNavbarSectionTabs) return UITableViewCellEditingStyleNone;
    return _entries[(NSUInteger)path.row][SGRNavbarURI] ? UITableViewCellEditingStyleDelete : UITableViewCellEditingStyleNone;
}

- (BOOL)tableView:(UITableView *)table shouldIndentWhileEditingRowAtIndexPath:(NSIndexPath *)path {
    return path.section == SGRNavbarSectionTabs;
}

- (NSIndexPath *)tableView:(UITableView *)table targetIndexPathForMoveFromRowAtIndexPath:(NSIndexPath *)from toProposedIndexPath:(NSIndexPath *)to {
    return to.section == SGRNavbarSectionTabs ? to : from;
}

- (void)tableView:(UITableView *)table moveRowAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSMutableDictionary *entry = _entries[(NSUInteger)from.row];
    [_entries removeObjectAtIndex:(NSUInteger)from.row];
    [_entries insertObject:entry atIndex:(NSUInteger)to.row];
    [self save];
}

- (void)tableView:(UITableView *)table commitEditingStyle:(UITableViewCellEditingStyle)style forRowAtIndexPath:(NSIndexPath *)path {
    if (style != UITableViewCellEditingStyleDelete) return;
    [_entries removeObjectAtIndex:(NSUInteger)path.row];
    [self save];
    [table deleteRowsAtIndexPaths:@[path] withRowAnimation:UITableViewRowAnimationAutomatic];
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (path.section == SGRNavbarSectionSwitch) {
        if (path.row == SGRNavbarSwitchCustomize) [self.navigationController pushViewController:[SGRBarEditorController new] animated:YES];
    } else if (path.section == SGRNavbarSectionTabs) {
        [self editEntry:_entries[(NSUInteger)path.row]];
    } else if (path.section == SGRNavbarSectionAdd) {
        _adding = [NSMutableDictionary dictionary];
        SGRTabLinkPickerPage *picker = [[SGRTabLinkPickerPage alloc] initWithDraft:_adding];
        [self.navigationController pushViewController:picker animated:YES];
    } else if ([self isResetRow:path]) {
        [self reset];
    }
}

- (void)toggle:(NSMutableDictionary *)entry {
    NSMutableDictionary *mutable = [entry mutableCopy];
    mutable[SGRNavbarHidden] = [entry[SGRNavbarHidden] boolValue] ? nil : @YES;
    NSUInteger index = [_entries indexOfObject:entry];
    if (index == NSNotFound) return;
    _entries[index] = mutable;
    [self save];
    [self.tableView reloadRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:(NSInteger)index inSection:SGRNavbarSectionTabs]]
                          withRowAnimation:UITableViewRowAnimationNone];
}

- (void)editEntry:(NSMutableDictionary *)entry {
    NSUInteger index = [_entries indexOfObject:entry];
    if (index == NSNotFound) return;
    SGRTabEditor *editor = [[SGRTabEditor alloc] initWithEntry:entry];
    __weak typeof(self) weakSelf = self;
    editor.changed = ^(NSDictionary *changed) {
        typeof(self) self_ = weakSelf;
        if (!self_) return;
        NSMutableDictionary *mutable = [changed mutableCopy];
        if ([mutable[SGRNavbarRemoved] boolValue]) {
            [self_->_entries removeObjectAtIndex:index];
        } else {
            [mutable removeObjectForKey:SGRNavbarRemoved];
            self_->_entries[index] = mutable;
        }
        [self_ save];
        [self_.tableView reloadData];
    };
    [self.navigationController pushViewController:editor animated:YES];
}

#pragma mark the row's menu

- (UIButton *)menuButtonForRow:(NSIndexPath *)path {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
    button.frame = CGRectMake(0, 0, 32, 32);
    button.tag = path.row;
    [button addTarget:self action:@selector(menuTapped:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)menuTapped:(UIButton *)button {
    if (button.tag >= (NSInteger)_entries.count) return;
    NSDictionary *entry = _entries[(NSUInteger)button.tag];
    BOOL stock = ![entry[SGRNavbarURI] isKindOfClass:NSString.class];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:entry[SGRNavbarTitle] message:stock ? @"Spotify's own tab" : entry[SGRNavbarURI]
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Rename and Icon" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self editEntry:[entry mutableCopy]];
    }]];
    if (button.tag > 0) [sheet addAction:[UIAlertAction actionWithTitle:@"Move Left" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self moveRow:button.tag to:button.tag - 1];
    }]];
    if (button.tag + 1 < (NSInteger)_entries.count) [sheet addAction:[UIAlertAction actionWithTitle:@"Move Right" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self moveRow:button.tag to:button.tag + 1];
    }]];
    if (stock) [sheet addAction:[UIAlertAction actionWithTitle:@"Use Spotify's icon and name" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSMutableDictionary *mutable = [entry mutableCopy];
        [mutable removeObjectForKey:SGRNavbarIcon];
        [mutable removeObjectForKey:SGRNavbarSymbol];
        [mutable removeObjectForKey:SGRNavbarCompact];
        self->_entries[(NSUInteger)button.tag] = mutable;
        [self save];
        [self.tableView reloadData];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = button;
    sheet.popoverPresentationController.sourceRect = button.bounds;
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)menuPicked:(NSInteger)row of:(NSDictionary *)entry {
    [self editEntry:[entry mutableCopy]];
}

- (void)moveRow:(NSInteger)from to:(NSInteger)to {
    if (from < 0 || to < 0 || from >= (NSInteger)_entries.count || to >= (NSInteger)_entries.count) return;
    NSMutableDictionary *entry = _entries[(NSUInteger)from];
    [_entries removeObjectAtIndex:(NSUInteger)from];
    [_entries insertObject:entry atIndex:(NSUInteger)to];
    [self save];
    [self.tableView reloadData];
}

- (void)miniSwitched:(UISwitch *)toggle {
}

- (BOOL)showsSeparate {
    return SGFlag(SGRKeyNavbarSeparateLast, NO);
}

- (void)separateSwitched:(UISwitch *)toggle {
    SGSetEnabled(SGRKeyNavbarSeparateLast, toggle.on);
}

- (void)symbolsSwitched:(UISwitch *)toggle {
    SGSetEnabled(SGRKeyNavbarSymbols, toggle.on);
}

- (void)fadeSwitched:(UISwitch *)toggle {
    SGSetEnabled(SGRKeyNavbarFade, toggle.on);
}

#pragma mark search and reset

- (NSArray *)searchSections {
    return @[@[@"Custom navbar", @"Apple-style icons", @"Tab bar labels", @"Separate last tab", @"Fade under the tab bar", @"Open with Keyboard"]];
}

- (BOOL)revealRowTitled:(NSString *)title inSection:(NSString *)section {
    return NO;
}

- (void)reset {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Use Spotify's order"
                                                                   message:@"Every tab of Spotify's comes back where Spotify put it, and the tabs you added go."
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        SGRSetNavbarLayout(@[]);
        SGRRefreshTabBar();
        self->_entries = SGRNavbarEntries();
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

UIViewController *SGRNavbarSettingsPage(void) {
    return [SGRNavbarPage new];
}

UIViewController *SGRNavbarEditorPage(void) {
    return [SGRNavbarPage new];
}
