// The Updater page and What's New, in Spour's own settings style. The release list comes from
// SGUpdater, whose service handler is unset here, so the page says so rather than reaching out.
#import <UIKit/UIKit.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Updater/SGUpdater.h"
#import "App/Compatibility.h"
#import "Shared/Updater/SGIPA.h"
#import "Shared/Updater/SGSigning.h"

NSString *const SGKeyAutoCheckUpdates = @"spotifyglass.update.autoCheck";

#pragma mark - a what's-new entry from a release

// One release as a What's New entry: its version is the title, its page is where to read it and its
// train is the kinds of change in it. `identity` is what tells two entries apart.
@interface SGNewEntry : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *page;
@property (nonatomic, copy) NSString *train;
- (NSString *)identity;
+ (instancetype)entryWithRelease:(SGUpdateRelease *)release;
+ (NSArray<SGNewEntry *> *)entriesFromReleases:(NSArray<SGUpdateRelease *> *)releases;
@end

@implementation SGNewEntry
- (NSString *)identity {
    return [NSString stringWithFormat:@"%@|%@|%@", self.title ?: @"", self.page ?: @"", self.train ?: @""];
}
+ (instancetype)entryWithRelease:(SGUpdateRelease *)release {
    if (!release.version.length) return nil;
    SGNewEntry *entry = [SGNewEntry new];
    entry.title = release.version;
    entry.page = release.url;
    NSMutableOrderedSet<NSString *> *kinds = [NSMutableOrderedSet orderedSet];
    for (SGUpdateChange *change in release.changes) if (change.kind.length) [kinds addObject:change.kind];
    entry.train = [[kinds array] componentsJoinedByString:@", "];
    return entry;
}
+ (NSArray<SGNewEntry *> *)entriesFromReleases:(NSArray<SGUpdateRelease *> *)releases {
    NSMutableArray<SGNewEntry *> *entries = [NSMutableArray array];
    for (SGUpdateRelease *release in releases) {
        SGNewEntry *entry = [self entryWithRelease:release];
        if (entry) [entries addObject:entry];
    }
    return entries;
}
@end

#pragma mark - update page

@interface SGUpdatePageController : SGPage
@end

@implementation SGUpdatePageController {
    NSArray<SGUpdateGroup *> *_groups;
    UIView *_intro;
    NSTimer *_ticker;
    BOOL _checking;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Updates";
    [self build];
    return self;
}

- (void)dealloc {
    [_ticker invalidate];
}

- (NSString *)introText {
    SGUpdateRelease *newest = SGUpdater.shared.newestRelease;
    if (!newest) return [NSString stringWithFormat:@"This build is %@. Nothing has been asked of an update service.", @(SG_VERSION)];
    if (!SGUpdater.shared.updateAvailable) return [NSString stringWithFormat:@"This build is %@, the newest there is.", @(SG_VERSION)];
    return [NSString stringWithFormat:@"%@ is out, and this build is %@. Everything in between is below.", newest.version, @(SG_VERSION)];
}

- (SGUpdateRow *)rowWithTitle:(NSString *)title subtitle:(NSString *)subtitle value:(NSString *(^)(void))value action:(void (^)(void))action {
    SGUpdateRow *row = [SGUpdateRow new];
    row.title = title;
    row.subtitle = subtitle;
    row.value = value;
    row.action = action;
    return row;
}

- (SGUpdateRow *)rowWithTitle:(NSString *)title subtitle:(NSString *)subtitle key:(NSString *)key {
    SGUpdateRow *row = [SGUpdateRow new];
    row.title = title;
    row.subtitle = subtitle;
    row.key = key;
    row.value = ^NSString *{ return SGFlag(key, NO) ? @"On" : @"Off"; };
    return row;
}

- (void)build {
    NSMutableArray<SGUpdateGroup *> *groups = [NSMutableArray array];

    SGUpdateGroup *version = [SGUpdateGroup new];
    version.title = @"Version";
    NSMutableArray<SGUpdateRow *> *rows = [NSMutableArray array];
    [rows addObject:[self rowWithTitle:@"This build" subtitle:nil value:^NSString *{ return @(SG_VERSION); } action:nil]];
    SGUpdateRelease *newest = SGUpdater.shared.newestRelease;
    if (newest) {
        [rows addObject:[self rowWithTitle:newest.version
                                 subtitle:newest.date
                                    value:^NSString *{ return SGUpdater.shared.updateAvailable ? @"New" : @"Current"; }
                                   action:^{ if (newest.url.length) SGOpenURL(newest.url); }]];
    }
    // Every release the updater knows, as SGNewEntry rows: the version, what kinds of change and a
    // tap to read it.
    for (SGNewEntry *entry in [SGNewEntry entriesFromReleases:SGUpdater.shared.releases]) {
        if ([entry.title isEqualToString:newest.version]) continue;
        [rows addObject:[self rowWithTitle:entry.title
                                 subtitle:entry.train.length ? entry.train : @"Release notes"
                                    value:nil
                                   action:^{ if (entry.page.length) SGOpenURL(entry.page); }]];
    }
    [rows addObject:[self rowWithTitle:@"Check now" subtitle:nil value:^NSString *{
        if (_checking) return @"Checking…";
        NSNumber *checked = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyUpdateChecked];
        return checked ? @"Checked" : @"Not checked";
    } action:^{ [self check]; }]];
    version.rows = rows;
    version.footer = @"Updates come from the service this build has; the GitHub Releases page always works.";
    [groups addObject:version];

    SGUpdateGroup *checking = [SGUpdateGroup new];
    checking.title = @"Checking";
    checking.rows = @[[self rowWithTitle:@"Auto check updates" subtitle:@"Once a day, quietly" key:SGKeyAutoCheckUpdates]];
    checking.footer = @"Nothing is sent when the service isn't set up.";
    [groups addObject:checking];

    NSMutableArray<SGUpdateRow *> *compat = [NSMutableArray array];
    [compat addObject:[self rowWithTitle:@"iPhone Duo compatibility"
                               subtitle:@"Tabs down the side, the player on both displays"
                                  value:^NSString *{ return SGFlag(SGKeyDuoCompatibility, NO) ? @"On" : @"Off"; }
                                 action:^{
        BOOL on = !SGFlag(SGKeyDuoCompatibility, NO);
        SGSetEnabled(SGKeyDuoCompatibility, on);
        [NSUserDefaults.standardUserDefaults setBool:YES forKey:SGKeyDuoPromptSeen];
        [self.tableView reloadData];
    }]];
    for (SGUpdateRow *row in SGCompatibilityUpdateRows()) [compat addObject:row];
    if (compat.count) {
        SGUpdateGroup *group = [SGUpdateGroup new];
        group.title = @"Compatibility";
        group.rows = compat;
        group.footer = @"Said once per cause, and always here.";
        [groups addObject:group];
    }

    SGUpdateGroup *ipa = [SGUpdateGroup new];
    ipa.title = @"Install";
    ipa.rows = @[
        [self rowWithTitle:@"Install another version" subtitle:@"Any release, rebuilt from this Spotify and signed on the phone" value:nil action:^{
            [self pickIPA];
        }],
        [self rowWithTitle:@"Add a certificate" subtitle:@"A .p12 and the profile that goes with it" value:^NSString *{
            SGSigningMaterial *material = SGUpdaterModel.shared.certificate;
            return material.identity.info.name ?: @"None";
        } action:^{
            [self pickCertificate];
        }],
    ];
    ipa.footer = @"Signing and installing happen on this iPhone; nothing leaves it.";
    [groups addObject:ipa];

    _groups = groups;
}

- (SGUpdateRow *)rowAt:(NSIndexPath *)indexPath {
    if (indexPath.section >= (NSInteger)_groups.count) return nil;
    NSArray<SGUpdateRow *> *rows = _groups[indexPath.section].rows;
    return indexPath.row < (NSInteger)rows.count ? rows[indexPath.row] : nil;
}

- (void)check {
    if (_checking) return;
    _checking = YES;
    [self.tableView reloadData];
    [SGUpdater.shared refreshWithReply:^(NSArray<SGUpdateRelease *> *releases, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_checking = NO;
            if (error) [NSUserDefaults.standardUserDefaults setObject:error.localizedDescription forKey:SGKeyUpdateNotice];
            [self build];
            [self.tableView reloadData];
        });
    }];
}

- (void)readStatus {
    [self build];
    [self.tableView reloadData];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    self.tableView.backgroundColor = SGPageBackground();
    UIView *intro = SGNote([self introText]);
    _intro = intro;
    self.tableView.tableHeaderView = intro;
    [self readStatus];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    if (_intro) SGFitNote(self.tableView, _intro, 8, 4);
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    _ticker = [NSTimer scheduledTimerWithTimeInterval:2 repeats:YES block:^(NSTimer *timer) {
        [self.tableView reloadData];
    }];
    [self.tableView reloadData];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [_ticker invalidate];
    _ticker = nil;
}

- (void)checkLanded {
    [self readStatus];
}

#pragma mark table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return _groups.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _groups[section].rows.count; }

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return _groups[section].title;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return _groups[section].footer;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SGUpdateRow *row = [self rowAt:indexPath];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"row"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"row"];
    cell.backgroundColor = SGCardBackground();
    cell.textLabel.text = row.title;
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.detailTextLabel.text = row.subtitle;
    cell.detailTextLabel.textColor = SGGrey();
    cell.textLabel.font = SGTitleFont();
    cell.detailTextLabel.font = SGSubtitleFont();
    cell.accessoryView = nil;
    cell.selectionStyle = row.action ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    if (row.key) {
        UISwitch *toggle = [UISwitch new];
        toggle.on = SGFlag(row.key, NO);
        toggle.tag = indexPath.section * 1000 + indexPath.row;
        [toggle addTarget:self action:@selector(toggled:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
    } else if (row.value) {
        UILabel *value = [UILabel new];
        value.text = row.value();
        value.textColor = SGGrey();
        value.font = SGSubtitleFont();
        [value sizeToFit];
        cell.accessoryView = value;
    }
    return cell;
}

- (void)toggled:(UISwitch *)toggle {
    SGUpdateRow *row = [self rowAt:[NSIndexPath indexPathForRow:toggle.tag % 1000 inSection:toggle.tag / 1000]];
    if (row.key) SGSetEnabled(row.key, toggle.on);
    [self.tableView reloadData];
}

- (BOOL)tableView:(UITableView *)tableView shouldHighlightRowAtIndexPath:(NSIndexPath *)indexPath {
    return [self rowAt:indexPath].action != nil;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    void (^action)(void) = [self rowAt:indexPath].action;
    if (action) action();
}

#pragma mark picking

- (void)presentPickerTypes:(NSArray<UTType *> *)types done:(void (^)(NSURL *url))done {
    SGUpdaterPickerDelegate *delegate = [SGUpdaterPickerDelegate new];
    delegate.done = done;
    objc_setAssociatedObject(self, (__bridge const void *)delegate, delegate, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    picker.delegate = delegate;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)pickIPA {
    [self presentPickerTypes:@[UTTypeItem] done:^(NSURL *url) {
        if (!url) return;
        NSError *error = nil;
        SGSpotifyIPA *ipa = [SGSpotifyIPA ipaWithURL:url error:&error];
        if (!ipa.isSpotify) {
            [self say:@"That isn't a Spotify IPA. Pick a decrypted .ipa of Spotify."];
            return;
        }
        SGUpdaterModel.shared.ipa = ipa;
        [self say:[NSString stringWithFormat:@"Spotify %@ is ready to install.", ipa.version]];
    }];
}

- (void)pickCertificate {
    [self presentPickerTypes:@[UTTypeItem] done:^(NSURL *p12) {
        if (!p12) return;
        UIAlertController *ask = [UIAlertController alertControllerWithTitle:@"Certificate Password"
            message:@"The .p12 is locked. The seller gave you its password with it." preferredStyle:UIAlertControllerStyleAlert];
        [ask addTextFieldWithConfigurationHandler:^(UITextField *field) { field.secureTextEntry = YES; }];
        [ask addAction:[UIAlertAction actionWithTitle:@"Next" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self pickProfileForP12:[NSData dataWithContentsOfURL:p12] password:ask.textFields.firstObject.text ?: @""];
        }]];
        [ask addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:ask animated:YES completion:nil];
    }];
}

- (void)pickProfileForP12:(NSData *)p12 password:(NSString *)password {
    [self presentPickerTypes:@[UTTypeItem] done:^(NSURL *url) {
        if (!url) return;
        NSError *error = nil;
        SGSigningMaterial *material = [SGSigningMaterial materialWithP12:p12 password:password
                                                                 profile:[NSData dataWithContentsOfURL:url] error:&error];
        if (!material) { [self say:error.localizedDescription]; return; }
        SGUpdaterModel.shared.certificate = material;
        [self say:[NSString stringWithFormat:@"%@ is ready.", material.identity.info.name ?: @"The certificate"]];
        [self.tableView reloadData];
    }];
}

- (void)say:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:nil message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

@end

UIViewController *SGUpdatePage(void) {
    return [[SGUpdatePageController alloc] init];
}

#pragma mark - what's new

@interface SGWhatsNewScroll : UIScrollView
@end

@implementation SGWhatsNewScroll
- (BOOL)touchesShouldCancelInContentView:(UIView *)view { return YES; }
@end

@interface SGWhatsNewItem : UIControl
@property (nonatomic) SGWhatsNewEntry *entry;
@end

@implementation SGWhatsNewItem {
    UILabel *_symbol, *_title, *_line;
}
- (instancetype)initWithEntry:(SGWhatsNewEntry *)entry {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _entry = entry;
    self.backgroundColor = SGCardBackground();
    self.layer.cornerRadius = 14;
    _symbol = [UILabel new];
    _symbol.text = entry.symbol;
    _symbol.font = [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold];
    _symbol.textColor = SGGreen();
    _title = [UILabel new];
    _title.text = entry.title;
    _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _title.textColor = UIColor.whiteColor;
    _title.numberOfLines = 0;
    _line = [UILabel new];
    _line.text = entry.line;
    _line.font = [UIFont systemFontOfSize:13];
    _line.textColor = SGGrey();
    _line.numberOfLines = 0;
    for (UILabel *label in @[_symbol, _title, _line]) [self addSubview:label];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, inset = 14;
    _symbol.frame = CGRectMake(inset, inset, 30, 28);
    _title.frame = CGRectMake(inset + 38, inset, width - inset * 2 - 38, 22);
    CGSize lineSize = [_line sizeThatFits:CGSizeMake(width - inset * 2, CGFLOAT_MAX)];
    _line.frame = CGRectMake(inset, CGRectGetMaxY(_title.frame) + 4, width - inset * 2, lineSize.height);
}
- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6 : 1;
}
@end

@interface SGWhatsNewReleaseRow : UIControl
- (BOOL)expanded;
- (void)setExpanded:(BOOL)expanded;
@end

@implementation SGWhatsNewReleaseRow {
    UIImageView *_chevron;
    BOOL _expanded;
    NSString *_version;
    UIStackView *_body;
}
- (instancetype)initWithRelease:(SGUpdateRelease *)release body:(UIStackView *)body {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _version = release.version;
    _body = body;
    self.backgroundColor = SGCardBackground();
    _chevron = [UIImageView new];
    _chevron.image = [UIImage systemImageNamed:@"chevron.right"];
    _chevron.tintColor = SGGrey();
    [self addSubview:_chevron];
    [self addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    return self;
}
- (void)setExpanded:(BOOL)expanded {
    _expanded = expanded;
    _body.hidden = !expanded;
    _chevron.transform = expanded ? CGAffineTransformMakeRotation(M_PI_2) : CGAffineTransformIdentity;
}
- (BOOL)expanded { return _expanded; }
- (void)toggle { self.expanded = !_expanded; [self sendActionsForControlEvents:UIControlEventValueChanged]; }
- (void)setHighlighted:(BOOL)highlighted { [super setHighlighted:highlighted]; self.alpha = highlighted ? 0.6 : 1; }
- (void)layoutSubviews {
    [super layoutSubviews];
    _chevron.frame = CGRectMake(self.bounds.size.width - 28, (self.bounds.size.height - 12) / 2, 16, 12);
}
@end

@interface SGWhatsNewController : UIViewController
- (instancetype)initWithLead:(NSArray<SGWhatsNewEntry *> *)lead afterUpdate:(BOOL)afterUpdate from:(UIViewController *)from;
@end

@implementation SGWhatsNewController {
    NSArray<SGWhatsNewEntry *> *_lead;
    BOOL _afterUpdate;
    UIViewController *_from;
    SGWhatsNewScroll *_scroll;
    UIView *_banner, *_bar;
    NSMutableArray<UIView *> *_entrance;
    BOOL _entered;
}

- (instancetype)initWithLead:(NSArray<SGWhatsNewEntry *> *)lead afterUpdate:(BOOL)afterUpdate from:(UIViewController *)from {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _lead = lead;
    _afterUpdate = afterUpdate;
    _from = from;
    _entrance = [NSMutableArray array];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    _scroll = [[SGWhatsNewScroll alloc] initWithFrame:self.view.bounds];
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];

    _banner = [UIView new];
    _banner.backgroundColor = SGCardBackground();
    [_scroll addSubview:_banner];

    UILabel *title = [UILabel new];
    title.text = _afterUpdate ? [NSString stringWithFormat:@"What's New in %@", @(SG_VERSION)] : @"What's New";
    title.font = [UIFont systemFontOfSize:32 weight:UIFontWeightBold];
    title.textColor = UIColor.whiteColor;
    title.numberOfLines = 0;
    [_banner addSubview:title];
    [_entrance addObject:title];

    UIStackView *stack = [[UIStackView alloc] initWithFrame:CGRectZero];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    [_scroll addSubview:stack];
    for (SGWhatsNewEntry *entry in _lead) {
        SGWhatsNewItem *item = [[SGWhatsNewItem alloc] initWithEntry:entry];
        [item addTarget:self action:@selector(open:) forControlEvents:UIControlEventTouchUpInside];
        item.tag = [_lead indexOfObject:entry];
        [stack addArrangedSubview:item];
        [_entrance addObject:item];
    }

    // The releases the updater knows, each folded to its notes.
    for (SGUpdateRelease *release in SGUpdater.shared.releases) {
        UIStackView *body = [[UIStackView alloc] initWithFrame:CGRectZero];
        body.axis = UILayoutConstraintAxisVertical;
        body.spacing = 6;
        for (SGUpdateChange *change in release.changes) {
            UILabel *line = [UILabel new];
            line.text = change.url.length ? [NSString stringWithFormat:@"• %@", change.text] : [NSString stringWithFormat:@"• %@", change.text];
            line.font = [UIFont systemFontOfSize:13];
            line.textColor = SGGrey();
            line.numberOfLines = 0;
            [body addArrangedSubview:line];
        }
        SGWhatsNewReleaseRow *row = [[SGWhatsNewReleaseRow alloc] initWithRelease:release body:body];
        [stack addArrangedSubview:row];
        [stack addArrangedSubview:body];
        body.hidden = YES;
    }

    _bar = [UIView new];
    [self.view addSubview:_bar];
    UIButton *done = [UIButton buttonWithType:UIButtonTypeSystem];
    [done setTitle:(_afterUpdate ? @"Continue" : @"Close") forState:UIControlStateNormal];
    [done addTarget:self action:@selector(finish) forControlEvents:UIControlEventTouchUpInside];
    [_bar addSubview:done];
    done.tag = 99;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    if (_entered) return;
    _entered = YES;
    for (UIView *view in _entrance) {
        view.alpha = 0;
        view.transform = CGAffineTransformMakeTranslation(0, 12);
    }
    [UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:0 animations:^{
        for (UIView *view in self->_entrance) {
            view.alpha = 1;
            view.transform = CGAffineTransformIdentity;
        }
    } completion:nil];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat barHeight = 64;
    _bar.frame = CGRectMake(0, bounds.size.height - barHeight, bounds.size.width, barHeight);
    _scroll.frame = CGRectMake(0, 0, bounds.size.width, bounds.size.height - barHeight);
    CGFloat width = bounds.size.width - 32, top = 24;
    _banner.frame = CGRectMake(16, top, width, 130);
    top += 150;
    for (UIView *view in _scroll.subviews) {
        if (view == _banner) continue;
        if ([view isKindOfClass:UIStackView.class]) {
            CGSize size = [view systemLayoutSizeFittingSize:CGSizeMake(width, 0)
                withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel];
            view.frame = CGRectMake(16, top, width, MAX(size.height, 1));
            top = CGRectGetMaxY(view.frame) + 24;
        }
    }
    _scroll.contentSize = CGSizeMake(bounds.size.width, top);
    _banner.subviews.firstObject.frame = CGRectMake(16, 16, width - 32, 100);
    ((UIButton *)[_bar viewWithTag:99]).frame = CGRectMake(16, 12, bounds.size.width - 32, 44);
}

- (void)toggle:(SGWhatsNewReleaseRow *)sender {
    UIView *body = nil;
    NSArray *siblings = sender.superview.subviews;
    NSUInteger index = [siblings indexOfObject:sender];
    if (index != NSNotFound && index + 1 < siblings.count) body = siblings[index + 1];
    BOOL expanded = body.isHidden;
    body.hidden = !expanded;
    sender.expanded = expanded;
    [self.view setNeedsLayout];
}

- (void)open:(SGWhatsNewItem *)sender {
    SGWhatsNewEntry *entry = sender.entry;
    if (entry.page && entry.page()) [self presentViewController:entry.page() animated:YES completion:nil];
}

- (void)finish {
    [SGUpdater.shared noteSeen];
    if (_afterUpdate) [self dismissViewControllerAnimated:YES completion:nil];
    else [self dismissViewControllerAnimated:YES completion:nil];
}

@end

UIViewController *SGWhatsNewPage(NSArray<SGWhatsNewEntry *> *lead, BOOL afterUpdate, UIViewController *from) {
    SGWhatsNewController *controller = [[SGWhatsNewController alloc] initWithLead:lead afterUpdate:afterUpdate from:from];
    controller.modalPresentationStyle = UIModalPresentationPageSheet;
    return controller;
}
