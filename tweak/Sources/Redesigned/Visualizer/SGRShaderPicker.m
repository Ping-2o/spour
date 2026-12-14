#import "SGRShaderPicker.h"
#import "Shared/Visualizer/Visualizer.h"
#import "Shared/Shader/SGShaderCatalog.h"
#import "Core/SGCore.h"

@interface SGRShaderPickerCell ()
@property (nonatomic, strong) UIImageView *stillView;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *badgeLabel;
@property (nonatomic, strong) UIImageView *heartView;
@property (nonatomic, strong) UIImageView *checkView;
@end

@implementation SGRShaderPickerCell
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.contentView.layer.cornerRadius = 14;
    self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    self.contentView.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];

    _stillView = [UIImageView new];
    _stillView.contentMode = UIViewContentModeScaleAspectFill;
    _stillView.clipsToBounds = YES;
    _stillView.layer.cornerRadius = 10;
    _stillView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_stillView];

    _nameLabel = [UILabel new];
    _nameLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_nameLabel];

    _badgeLabel = [UILabel new];
    _badgeLabel.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightMedium];
    _badgeLabel.textColor = UIColor.secondaryLabelColor;
    _badgeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_badgeLabel];

    _heartView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart.fill"]];
    _heartView.tintColor = UIColor.systemPinkColor;
    _heartView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_heartView];

    _checkView = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill"]];
    _checkView.tintColor = UIColor.labelColor;
    _checkView.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_checkView];

    [NSLayoutConstraint activateConstraints:@[
        [_stillView.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:8],
        [_stillView.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:8],
        [_stillView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-8],
        [_stillView.heightAnchor constraintEqualToAnchor:_stillView.widthAnchor multiplier:0.62],
        [_nameLabel.topAnchor constraintEqualToAnchor:_stillView.bottomAnchor constant:6],
        [_nameLabel.leadingAnchor constraintEqualToAnchor:_stillView.leadingAnchor],
        [_nameLabel.trailingAnchor constraintLessThanOrEqualToAnchor:_heartView.leadingAnchor constant:-4],
        [_badgeLabel.topAnchor constraintEqualToAnchor:_nameLabel.bottomAnchor],
        [_badgeLabel.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
        [_badgeLabel.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-8],
        [_heartView.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-8],
        [_heartView.centerYAnchor constraintEqualToAnchor:_nameLabel.centerYAnchor],
        [_checkView.trailingAnchor constraintEqualToAnchor:_heartView.trailingAnchor],
        [_checkView.centerYAnchor constraintEqualToAnchor:_stillView.centerYAnchor],
    ]];
    return self;
}

- (void)setIdentifier:(NSString *)identifier {
    _identifier = [identifier copy];
    SGShaderEntry *entry = [SGShaderCatalog.sharedCatalog entryNamed:identifier];
    self.nameLabel.text = entry.displayName ?: ([identifier isEqualToString:@"default"] ? @"Default" : identifier);
    self.badgeLabel.text = entry ? (entry.kind.length ? entry.kind : @"shader")
        : ([identifier isEqualToString:@"default"] ? @"built in" : @"shader");
    self.heartView.hidden = !SGVisualizerFavourite(identifier);
    [self updateCheck];
    // A shader's preview still comes from the store, which is not here; the tile keeps its glass.
    self.stillView.image = nil;
    self.stillView.backgroundColor = [UIColor colorWithWhite:1 alpha:0.04];
}

- (void)setSelectedIdentifier:(NSString *)selectedIdentifier {
    _selectedIdentifier = [selectedIdentifier copy];
    [self updateCheck];
}

- (void)updateCheck {
    NSString *current = _selectedIdentifier ?: (SGVisualizerShaderID() ?: @"default");
    self.checkView.hidden = ![_identifier isEqualToString:current];
}

- (UIImageView *)still { return _stillView; }
- (UILabel *)name { return _nameLabel; }
- (UILabel *)badge { return _badgeLabel; }
- (UIImageView *)heart { return _heartView; }
- (UIImageView *)check { return _checkView; }
@end

@interface SGRShaderPicker () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout, UISearchBarDelegate>
@end

@implementation SGRShaderPicker {
    NSString *_source;
    BOOL _editing, _automaticOpen;
    NSString *_query;
    NSArray<NSString *> *_shown;
    UISearchBar *_search;
    UIScrollView *_chips;
    UIView *_bar;
    UILabel *_barTitle, *_barNote, *_empty;
    UIButton *_barEdit, *_barMain;
    UICollectionView *_grid;
    void (^_picked)(NSString *, BOOL);
}

- (instancetype)initWithSource:(NSString *)source edit:(BOOL)editing {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _source = source.length ? source : @"All";
    _editing = editing;
    _query = @"";
    self.title = @"Shaders";
    return self;
}

- (void)dealloc {
    _picked = nil;
    _grid.dataSource = nil;
    _grid.delegate = nil;
    _search.delegate = nil;
}

- (void)setPicked:(void (^)(NSString *, BOOL))picked { _picked = [picked copy]; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.systemBackgroundColor;

    _search = [[UISearchBar alloc] init];
    _search.placeholder = @"Search shaders";
    _search.delegate = self;
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_search];

    _chips = [UIScrollView new];
    _chips.showsHorizontalScrollIndicator = NO;
    _chips.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_chips];

    UICollectionViewFlowLayout *flow = [UICollectionViewFlowLayout new];
    flow.minimumInteritemSpacing = 10;
    flow.minimumLineSpacing = 10;
    flow.sectionInset = UIEdgeInsetsMake(10, 16, 10, 16);
    _grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:flow];
    _grid.backgroundColor = UIColor.clearColor;
    _grid.dataSource = self;
    _grid.delegate = self;
    _grid.translatesAutoresizingMaskIntoConstraints = NO;
    [_grid registerClass:SGRShaderPickerCell.class forCellWithReuseIdentifier:@"shader"];
    [self.view addSubview:_grid];

    _empty = [UILabel new];
    _empty.text = @"No shader has that name";
    _empty.textColor = UIColor.secondaryLabelColor;
    _empty.textAlignment = NSTextAlignmentCenter;
    _empty.hidden = YES;
    _empty.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_empty];

    _bar = [UIView new];
    _bar.backgroundColor = UIColor.secondarySystemBackgroundColor;
    _bar.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_bar];

    _barTitle = [UILabel new];
    _barTitle.font = [UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    _barTitle.translatesAutoresizingMaskIntoConstraints = NO;
    [_bar addSubview:_barTitle];

    _barNote = [UILabel new];
    _barNote.font = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
    _barNote.textColor = UIColor.secondaryLabelColor;
    _barNote.translatesAutoresizingMaskIntoConstraints = NO;
    [_bar addSubview:_barNote];

    _barEdit = [UIButton buttonWithType:UIButtonTypeSystem];
    [_barEdit addTarget:self action:@selector(startEditing) forControlEvents:UIControlEventTouchUpInside];
    _barEdit.translatesAutoresizingMaskIntoConstraints = NO;
    [_bar addSubview:_barEdit];

    _barMain = [UIButton buttonWithType:UIButtonTypeSystem];
    [_barMain setTitle:@"Browse Shaders…" forState:UIControlStateNormal];
    [_barMain addTarget:self action:@selector(barTapped) forControlEvents:UIControlEventTouchUpInside];
    _barMain.translatesAutoresizingMaskIntoConstraints = NO;
    [_bar addSubview:_barMain];

    [NSLayoutConstraint activateConstraints:@[
        [_search.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_search.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:8],
        [_search.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-8],
        [_chips.topAnchor constraintEqualToAnchor:_search.bottomAnchor],
        [_chips.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_chips.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_chips.heightAnchor constraintEqualToConstant:40],
        [_grid.topAnchor constraintEqualToAnchor:_chips.bottomAnchor],
        [_grid.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_grid.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_grid.bottomAnchor constraintEqualToAnchor:_bar.topAnchor],
        [_empty.centerXAnchor constraintEqualToAnchor:_grid.centerXAnchor],
        [_empty.centerYAnchor constraintEqualToAnchor:_grid.centerYAnchor],
        [_bar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_bar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_bar.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
        [_bar.heightAnchor constraintEqualToConstant:84],
        [_barTitle.topAnchor constraintEqualToAnchor:_bar.topAnchor constant:10],
        [_barTitle.leadingAnchor constraintEqualToAnchor:_bar.leadingAnchor constant:16],
        [_barEdit.trailingAnchor constraintEqualToAnchor:_bar.trailingAnchor constant:-16],
        [_barEdit.centerYAnchor constraintEqualToAnchor:_barTitle.centerYAnchor],
        [_barNote.topAnchor constraintEqualToAnchor:_barTitle.bottomAnchor constant:2],
        [_barNote.leadingAnchor constraintEqualToAnchor:_barTitle.leadingAnchor],
        [_barMain.trailingAnchor constraintEqualToAnchor:_bar.trailingAnchor constant:-16],
        [_barMain.centerYAnchor constraintEqualToAnchor:_barNote.centerYAnchor],
    ]];
    [self reloadChips];
    [self reloadBar];
    [self reloadGrid];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UICollectionViewFlowLayout *flow = (UICollectionViewFlowLayout *)_grid.collectionViewLayout;
    CGFloat width = _grid.bounds.size.width;
    NSInteger columns = width > 700 ? 4 : width > 420 ? 3 : 2;
    CGFloat side = floor((width - 32 - (columns - 1) * 10) / columns);
    flow.itemSize = CGSizeMake(side, side * 0.62 + 48);
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (_automaticOpen) { _automaticOpen = NO; [self reloadGrid]; }
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
}

- (void)changed { [self reload]; }

- (BOOL)catalogMode { return _catalogKind.length > 0; }

- (NSString *)catalogTitle {
    if ([_catalogKind isEqualToString:@"scene"]) return @"Scenes";
    if ([_catalogKind isEqualToString:@"bar"]) return @"Tab bar";
    return [_catalogKind capitalizedString];
}

- (NSArray<NSString *> *)chipSources {
    if ([self catalogMode]) return @[[self catalogTitle]];
    NSMutableArray *sources = [NSMutableArray arrayWithObjects:@"All", @"Favourites", @"Recent", nil];
    [sources addObjectsFromArray:SGVisualizerCollectionNames()];
    return sources;
}

- (UIButton *)chipTitled:(NSString *)title count:(NSInteger)count glyph:(NSString *)glyph on:(BOOL)on action:(void (^)(void))action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *configuration = [UIButtonConfiguration plainButtonConfiguration];
    configuration.title = count > 0 ? [NSString stringWithFormat:@"%@ %ld", title, (long)count] : title;
    configuration.contentInsets = NSDirectionalEdgeInsetsMake(5, 12, 5, 12);
    configuration.baseForegroundColor = on ? UIColor.systemBackgroundColor : UIColor.labelColor;
    configuration.titleTextAttributesTransformer = ^NSDictionary<NSAttributedStringKey, id> * (NSDictionary<NSAttributedStringKey, id> *attributes) {
        NSMutableDictionary *styled = [attributes mutableCopy];
        styled[NSFontAttributeName] = [UIFont preferredFontForTextStyle:UIFontTextStyleCaption1];
        return styled;
    };
    button.configuration = configuration;
    button.backgroundColor = on ? UIColor.labelColor : [UIColor colorWithWhite:1 alpha:0.08];
    button.layer.cornerRadius = 14;
    if (action) [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *sender) { action(); }] forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)reloadChips {
    for (UIView *view in _chips.subviews) [view removeFromSuperview];
    CGFloat x = 16;
    NSArray *sources = [self chipSources];
    NSDictionary<NSString *, NSArray *> *counts = @{
        @"All": [self itemsOf:@"All"], @"Favourites": SGVisualizerList(SGKeyVisualizerFavourites),
        @"Recent": SGVisualizerList(SGKeyVisualizerRecent),
    };
    for (NSString *source in sources) {
        NSArray *items = [self catalogMode] ? [self itemsOf:source]
            : (counts[source] ?: SGVisualizerCollectionShaders(source));
        UIButton *chip = [self chipTitled:source count:items.count glyph:nil on:[source isEqualToString:_source] action:^{
            self->_source = source;
            [self reloadChips];
            [self reloadGrid];
        }];
        [chip sizeToFit];
        chip.frame = CGRectMake(x, 4, chip.bounds.size.width, 32);
        x = CGRectGetMaxX(chip.frame) + 8;
        [_chips addSubview:chip];
    }
    _chips.contentSize = CGSizeMake(x, 40);
}

- (void)reloadBar {
    _barTitle.text = [self catalogMode] ? [self catalogTitle]
        : (_editing ? @"Edit shaders" : @"Shaders");
    _barNote.text = [self catalogMode] ? [NSString stringWithFormat:@"%lu shaders", (unsigned long)_shown.count]
        : (_editing ? @"Tap a shader to add or take it out" : [NSString stringWithFormat:@"%lu today", (unsigned long)_shown.count]);
    _barEdit.hidden = [self catalogMode];
    _barMain.hidden = [self catalogMode];
    [_barEdit setTitle:_editing ? @"Done" : @"Edit" forState:UIControlStateNormal];
}

- (NSArray<NSString *> *)itemsOf:(NSString *)source {
    if ([self catalogMode]) {
        NSMutableArray<NSString *> *items = [NSMutableArray array];
        for (SGShaderEntry *entry in [SGShaderCatalog.sharedCatalog entriesOfKind:_catalogKind]) {
            [items addObject:entry.name];
        }
        return items;
    }
    NSMutableArray<NSString *> *items = [NSMutableArray arrayWithObject:@"default"];
    if ([source isEqualToString:@"All"]) {
        [items addObjectsFromArray:SGVisualizerList(SGKeyVisualizerFavourites)];
        [items addObjectsFromArray:SGVisualizerList(SGKeyVisualizerRecent)];
        for (NSString *name in SGVisualizerCollectionNames()) [items addObjectsFromArray:SGVisualizerCollectionShaders(name)];
    } else if ([source isEqualToString:@"Favourites"]) {
        [items addObjectsFromArray:SGVisualizerList(SGKeyVisualizerFavourites)];
    } else if ([source isEqualToString:@"Recent"]) {
        [items addObjectsFromArray:SGVisualizerList(SGKeyVisualizerRecent)];
    } else {
        [items addObjectsFromArray:SGVisualizerCollectionShaders(source)];
    }
    NSMutableArray *unique = [NSMutableArray array];
    for (NSString *identifier in items) if (![unique containsObject:identifier]) [unique addObject:identifier];
    return unique;
}

- (void)reloadGrid {
    NSArray *items = [self itemsOf:_source];
    if (_query.length) {
        NSPredicate *filter = [NSPredicate predicateWithFormat:@"self CONTAINS[c] %@", _query];
        items = [items filteredArrayUsingPredicate:filter];
    }
    _shown = [self catalogMode] ? items : [items sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    _empty.hidden = _shown.count > 0;
    [_grid reloadData];
    [self reloadBar];
}

- (void)reload {
    [self reloadChips];
    [self reloadGrid];
}

- (void)took:(NSString *)identifier of:(id)sender {
    // The still taker belongs to the shader store; without one the tile keeps its glass.
}

- (void)choose:(NSString *)identifier {
    if (!identifier.length) return;
    if (_chosen) {
        _chosen(identifier);
    } else {
        SGSetVisualizerShaderID(identifier);
        SGVisualizerAddToList(SGKeyVisualizerRecent, identifier);
        if (_picked) _picked(identifier, SGVisualizerFavourite(identifier));
    }
    if (self.navigationController.viewControllers.count > 1) [self.navigationController popViewControllerAnimated:YES];
    else [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)startEditing {
    if ([self catalogMode]) return;
    _editing = !_editing;
    [self reload];
}

- (void)newCollection {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"New Collection…" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"Name"; }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Create" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *name = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!name.length) return;
        self->_source = name;
        SGVisualizerCreateCollection(name);
        [self reload];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)barTapped {
    NSURL *url = [NSURL URLWithString:@"https://chroma.pw/shaders/docs"];
    [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
}

- (void)expand {
    _automaticOpen = YES;
    [self reloadGrid];
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return _shown.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    SGRShaderPickerCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"shader" forIndexPath:indexPath];
    NSString *current = _selection ? _selection() : nil;
    cell.selectedIdentifier = current ?: (SGVisualizerShaderID() ?: @"default");
    cell.identifier = _shown[indexPath.item];
    return cell;
}

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
    return ((UICollectionViewFlowLayout *)layout).itemSize;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    NSString *identifier = _shown[indexPath.item];
    if (!_editing) { [self choose:identifier]; return; }
    NSString *collection = [_source isEqualToString:@"All"] || [_source isEqualToString:@"Recent"] ? nil : _source;
    if ([collection isEqualToString:@"Favourites"]) {
        [self setFavourite:!SGVisualizerFavourite(identifier) of:identifier];
    } else if (collection.length) {
        if ([SGVisualizerCollectionShaders(collection) containsObject:identifier]) SGVisualizerRemoveFromCollection(collection, identifier);
        else SGVisualizerAddToCollection(collection, identifier);
        [self reload];
    } else {
        [self setFavourite:!SGVisualizerFavourite(identifier) of:identifier];
    }
}

- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)collectionView configurationForItemsAtIndexPaths:(NSArray<NSIndexPath *> *)indexPaths point:(CGPoint)point {
    NSString *identifier = _shown[indexPaths.firstObject.item];
    return [UIContextMenuConfiguration configurationWithIdentifier:identifier previewProvider:nil
        actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) { return [self menuFor:identifier]; }];
}

- (UIView *)toastAnchor { return _bar; }

- (UIMenu *)menuFor:(NSString *)identifier {
    UIAction *use = [UIAction actionWithTitle:@"Use" image:[UIImage systemImageNamed:@"checkmark"] identifier:nil
        handler:^(__kindof UIAction *action) { [self choose:identifier]; }];
    if ([self catalogMode]) return [UIMenu menuWithChildren:@[use]];
    BOOL favourite = SGVisualizerFavourite(identifier);
    UIAction *heart = [UIAction actionWithTitle:favourite ? @"Take the favourite back" : @"Favourite"
        image:[UIImage systemImageNamed:favourite ? @"heart.slash" : @"heart"] identifier:nil
        handler:^(__kindof UIAction *action) { [self setFavourite:!favourite of:identifier]; }];
    UIAction *remove = [UIAction actionWithTitle:@"Remove" image:[UIImage systemImageNamed:@"trash"] identifier:nil
        handler:^(__kindof UIAction *action) { [self askDelete:identifier]; }];
    remove.attributes = UIMenuElementAttributesDestructive;
    return [UIMenu menuWithChildren:@[use, heart, remove]];
}

- (void)setFavourite:(BOOL)favourite of:(NSString *)identifier {
    SGVisualizerSetFavourite(identifier, favourite);
    if (!favourite) SGVisualizerRemoveFromList(SGKeyVisualizerRecent, identifier);
    [self reload];
}

- (void)askDelete:(NSString *)identifier {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Remove shader?" message:identifier preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Remove" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        SGVisualizerSetFavourite(identifier, NO);
        SGVisualizerRemoveFromList(SGKeyVisualizerRecent, identifier);
        for (NSString *name in SGVisualizerCollectionNames()) SGVisualizerRemoveFromCollection(name, identifier);
        [self reload];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text {
    _query = [text copy];
    [self reloadGrid];
}

- (void)searchBarTextDidBeginEditing:(UISearchBar *)searchBar { [self expand]; }
- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar { [searchBar resignFirstResponder]; }
@end
