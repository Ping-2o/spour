#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/LocalFiles/LocalFiles.h"
#import "LocalFiles.h"
#import "LocalCells.h"

NSNotificationName const SGRLTagsChangedNotification = @"SGRLTagsChangedNotification";

static const CGFloat kArt = 44;

static UILabel *CellLabel(UIFontTextStyle style, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = SGRFont(style, weight, UIContentSizeCategoryExtraExtraLarge);
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

#pragma mark - SGRLSongCell

@implementation SGRLSongCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    _cover = [[SGRLImageView alloc] initWithFrame:CGRectZero];
    _cover.layer.cornerRadius = SGRRadiusThumb;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _number = CellLabel(UIFontTextStyleFootnote, UIFontWeightMedium, SGRTertiary());
    _number.textAlignment = NSTextAlignmentCenter;
    _title = CellLabel(UIFontTextStyleBody, UIFontWeightMedium, SGRPrimary());
    _artist = CellLabel(UIFontTextStyleFootnote, UIFontWeightRegular, SGRSecondary());
    _more = [UIButton buttonWithType:UIButtonTypeSystem];
    [_more setImage:[UIImage systemImageNamed:@"ellipsis"] forState:UIControlStateNormal];
    _more.tintColor = SGRSecondary();
    [_more addTarget:self action:@selector(morePressed) forControlEvents:UIControlEventTouchUpInside];
    _explicitMark = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"e.square.fill"]];
    _explicitMark.tintColor = SGRTertiary();
    _explicitMark.hidden = YES;
    for (UIView *view in @[ _cover, _number, _title, _artist, _more, _explicitMark ]) [self.contentView addSubview:view];
    return self;
}

- (void)morePressed { if (self.moreTapped) self.moreTapped(); }

- (void)showSong:(SGLocalSong *)song numbered:(BOOL)numbered {
    _number.hidden = !numbered;
    _number.text = numbered ? [NSString stringWithFormat:@"%ld", (long)song.trackNumber] : nil;
    _title.text = song.title;
    _artist.text = song.artist;
    _explicitMark.hidden = !song.explicitRated;
    [_cover showSong:song points:kArt];
    [self setNeedsLayout];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [_cover clear];
    _title.text = nil;
    _artist.text = nil;
    _number.text = nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    CGFloat height = bounds.size.height, width = bounds.size.width;
    CGFloat x = SGRSideMargin;
    if (!_number.hidden) {
        _number.frame = CGRectMake(x, (height - 18) / 2, 24, 18);
        x += 30;
    }
    _cover.frame = CGRectMake(x, (height - kArt) / 2, kArt, kArt);
    CGFloat textX = CGRectGetMaxX(_cover.frame) + 12;
    CGFloat right = width - SGRSideMargin - 30;
    _title.frame = CGRectMake(textX, 10, MAX(0, right - textX), 22);
    _artist.frame = CGRectMake(textX, height - 30, MAX(0, right - textX), 18);
    _more.frame = CGRectMake(width - SGRSideMargin - 24, (height - 30) / 2, 30, 30);
    CGFloat markX = _explicitMark.hidden ? 0 : 18;
    _explicitMark.frame = CGRectMake(_more.frame.origin.x - markX, (height - 14) / 2, 14, 14);
}
@end

#pragma mark - SGRLNavCell

@implementation SGRLNavCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    _icon = [[UIImageView alloc] initWithFrame:CGRectZero];
    _icon.contentMode = UIViewContentModeScaleAspectFit;
    _icon.tintColor = SGRSecondary();
    _label = CellLabel(UIFontTextStyleBody, UIFontWeightMedium, SGRPrimary());
    _count = CellLabel(UIFontTextStyleFootnote, UIFontWeightRegular, SGRTertiary());
    _count.textAlignment = NSTextAlignmentRight;
    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = SGRTertiary();
    _chevron.contentMode = UIViewContentModeScaleAspectFit;
    for (UIView *view in @[ _icon, _label, _count, _chevron ]) [self.contentView addSubview:view];
    return self;
}

- (void)showTitle:(NSString *)title symbol:(NSString *)symbol count:(NSString *)count {
    _label.text = title;
    _icon.image = [UIImage systemImageNamed:symbol ?: @"folder"];
    _count.text = count;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    CGFloat height = bounds.size.height, width = bounds.size.width;
    _icon.frame = CGRectMake(SGRSideMargin, (height - 24) / 2, 24, 24);
    _chevron.frame = CGRectMake(width - SGRSideMargin - 8, (height - 16) / 2, 8, 16);
    CGFloat countWidth = MIN(120, MAX(0, width / 3));
    _count.frame = CGRectMake(CGRectGetMinX(_chevron.frame) - 8 - countWidth, 0, countWidth, height);
    CGFloat textX = CGRectGetMaxX(_icon.frame) + 12;
    _label.frame = CGRectMake(textX, 0, MAX(0, CGRectGetMinX(_count.frame) - 8 - textX), height);
}
@end

#pragma mark - SGRLHeaderCell

@implementation SGRLHeaderCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    _label = CellLabel(UIFontTextStyleTitle3, UIFontWeightBold, SGRPrimary());
    _trailing = CellLabel(UIFontTextStyleFootnote, UIFontWeightRegular, SGRTertiary());
    _trailing.textAlignment = NSTextAlignmentRight;
    [self.contentView addSubview:_label];
    [self.contentView addSubview:_trailing];
    return self;
}

- (void)showTitle:(NSString *)title trailing:(NSString *)trailing {
    _label.text = title;
    _trailing.text = trailing;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    _label.frame = CGRectMake(SGRSideMargin, 0, bounds.size.width - 2 * SGRSideMargin - 80, bounds.size.height);
    _trailing.frame = CGRectMake(bounds.size.width - SGRSideMargin - 80, 0, 80, bounds.size.height);
}
@end

#pragma mark - SGRLNoteCell

@implementation SGRLNoteCell {
    void (^_action)(void);
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    _label = CellLabel(UIFontTextStyleSubheadline, UIFontWeightRegular, SGRSecondary());
    _label.numberOfLines = 0;
    _button = [UIButton buttonWithType:UIButtonTypeSystem];
    [_button addTarget:self action:@selector(pressed) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_label];
    [self.contentView addSubview:_button];
    return self;
}

- (void)showText:(NSString *)text button:(NSString *)buttonTitle action:(void (^)(void))action {
    _label.text = text;
    _action = [action copy];
    [_button setTitle:buttonTitle forState:UIControlStateNormal];
    _button.hidden = buttonTitle.length == 0;
    [self setNeedsLayout];
}

- (void)pressed { if (_action) _action(); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    CGFloat width = bounds.size.width - 2 * SGRSideMargin;
    _label.frame = CGRectMake(SGRSideMargin, 12, width, MAX(0, bounds.size.height - 24 - (_button.hidden ? 0 : 28)));
    if (!_button.hidden) _button.frame = CGRectMake(SGRSideMargin, CGRectGetMaxY(_label.frame) + 4, width, 24);
}
@end

#pragma mark - SGRLTitleCell

@implementation SGRLTitleCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    _label = CellLabel(UIFontTextStyleLargeTitle, UIFontWeightBold, SGRPrimary());
    [self.contentView addSubview:_label];
    return self;
}

- (void)showTitle:(NSString *)title {
    _label.text = title;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    _label.frame = CGRectMake(SGRSideMargin, 0, bounds.size.width - 2 * SGRSideMargin, bounds.size.height);
}
@end

#pragma mark - SGRLButtonsCell

@implementation SGRLButtonsCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    UIButtonConfiguration *playConfig = [UIButtonConfiguration filledButtonConfiguration];
    playConfig.title = @"Play";
    playConfig.image = [UIImage systemImageNamed:@"play.fill"];
    playConfig.imagePadding = 8;
    playConfig.baseBackgroundColor = SGRPrimary();
    playConfig.baseForegroundColor = UIColor.blackColor;
    _play = [UIButton buttonWithConfiguration:playConfig primaryAction:nil];
    _play.layer.cornerRadius = SGRActionHeight / 2;
    _play.layer.cornerCurve = kCACornerCurveContinuous;
    _play.clipsToBounds = YES;

    UIButtonConfiguration *shuffleConfig = [UIButtonConfiguration tintedButtonConfiguration];
    shuffleConfig.title = @"Shuffle";
    shuffleConfig.image = [UIImage systemImageNamed:@"shuffle"];
    shuffleConfig.imagePadding = 8;
    shuffleConfig.baseForegroundColor = SGRPrimary();
    shuffleConfig.baseBackgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _shuffle = [UIButton buttonWithConfiguration:shuffleConfig primaryAction:nil];
    _shuffle.layer.cornerRadius = SGRActionHeight / 2;
    _shuffle.layer.cornerCurve = kCACornerCurveContinuous;
    _shuffle.clipsToBounds = YES;

    [_play addTarget:self action:@selector(playPressed) forControlEvents:UIControlEventTouchUpInside];
    [_shuffle addTarget:self action:@selector(shufflePressed) forControlEvents:UIControlEventTouchUpInside];
    [self.contentView addSubview:_play];
    [self.contentView addSubview:_shuffle];
    return self;
}

- (void)playPressed { if (self.playTapped) self.playTapped(); }
- (void)shufflePressed { if (self.shuffleTapped) self.shuffleTapped(); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    CGFloat width = bounds.size.width - 2 * SGRSideMargin;
    CGFloat y = (bounds.size.height - SGRActionHeight) / 2;
    _play.frame = CGRectMake(SGRSideMargin, y, width * 0.58, SGRActionHeight);
    _shuffle.frame = CGRectMake(CGRectGetMaxX(_play.frame) + SGRActionSpacing, y,
                                width - _play.frame.size.width - SGRActionSpacing, SGRActionHeight);
}
@end

#pragma mark - SGRLFieldRow

@implementation SGRLFieldRow

- (instancetype)initWithField:(NSUInteger)field name:(NSString *)name value:(NSString *)value current:(NSString *)current {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _field = field;
    _name = CellLabel(UIFontTextStyleBody, UIFontWeightMedium, SGRPrimary());
    _name.text = name;
    _value = CellLabel(UIFontTextStyleBody, UIFontWeightRegular, SGRSecondary());
    _value.text = value;
    _value.textAlignment = NSTextAlignmentRight;
    _current = CellLabel(UIFontTextStyleFootnote, UIFontWeightRegular, SGRTertiary());
    _current.text = current;
    _current.textAlignment = NSTextAlignmentRight;
    _check = [[UIImageView alloc] initWithFrame:CGRectZero];
    _check.tintColor = SGRAccent();
    _thumb = [[UIImageView alloc] initWithFrame:CGRectZero];
    _thumb.hidden = YES;
    _thumb.layer.cornerRadius = SGRRadiusThumb;
    _thumb.clipsToBounds = YES;
    for (UIView *view in @[ _check, _thumb, _name, _value, _current ]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:view];
    }
    _valueTrailing = [_value.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-SGRSideMargin];
    _currentTrailing = [_current.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-SGRSideMargin];
    [NSLayoutConstraint activateConstraints:@[
        [_check.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:SGRSideMargin],
        [_check.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_check.widthAnchor constraintEqualToConstant:20],
        [_check.heightAnchor constraintEqualToConstant:20],
        [_thumb.leadingAnchor constraintEqualToAnchor:_check.trailingAnchor constant:8],
        [_thumb.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_thumb.widthAnchor constraintEqualToConstant:28],
        [_thumb.heightAnchor constraintEqualToConstant:28],
        [_name.leadingAnchor constraintEqualToAnchor:_thumb.trailingAnchor constant:8],
        [_name.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_value.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        _valueTrailing,
        _currentTrailing,
        [_current.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
    ]];
    [self addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    [self refreshCheck];
    return self;
}

- (void)showThumb {
    _thumb.hidden = NO;
}

- (void)refreshCheck {
    _check.image = [UIImage systemImageNamed:_checked ? @"checkmark.circle.fill" : @"circle"];
    _check.tintColor = _checked ? SGRAccent() : SGRTertiary();
}

- (void)toggle {
    _checked = !_checked;
    [self refreshCheck];
}

@end

#pragma mark - SGRLMoveSheet

@implementation SGRLMoveSheet {
    NSString *_folder;
    NSArray<NSString *> *_folders;
}

- (instancetype)initWithFolder:(NSString *)folder {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (!self) return nil;
    _folder = folder ?: @"";
    [self reload];
    return self;
}

- (void)reload {
    _folders = [[SGLocalLibrary shared] listFolder:_folder].folders ?: @[];
    self.relatives = _folders;
    [self.tableView reloadData];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.title = @"Move";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel
                                                                                        target:self action:@selector(cancel)];
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)newFolder {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"New Folder" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.placeholder = @"Name"; }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Create" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *name = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!name.length || [name containsString:@"/"]) return;
        NSString *path = self->_folder.length ? [self->_folder stringByAppendingPathComponent:name] : name;
        NSString *absolute = [SGLocalRootPath() stringByAppendingPathComponent:path];
        if (![NSFileManager.defaultManager createDirectoryAtPath:absolute withIntermediateDirectories:YES attributes:nil error:NULL]) return;
        [self reload];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)moveHere {
    if (self.done) self.done(_folder.length ? _folder : nil);
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 0) return _folder.length ? 1 : 0;
    if (section == 1) return _folders.count;
    return 2;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.backgroundColor = SGRElevated(SGRNeutralField());
    cell.textLabel.textColor = SGRPrimary();
    if (indexPath.section == 0) {
        cell.textLabel.text = @"..";
        cell.imageView.image = [UIImage systemImageNamed:@"arrow.up"];
    } else if (indexPath.section == 1) {
        cell.textLabel.text = _folders[indexPath.row];
        cell.imageView.image = [UIImage systemImageNamed:@"folder"];
    } else if (indexPath.row == 0) {
        cell.textLabel.text = @"New Folder…";
        cell.imageView.image = [UIImage systemImageNamed:@"folder.badge.plus"];
    } else {
        cell.textLabel.text = @"Move Here";
        cell.textLabel.textColor = SGRAccent();
        cell.imageView.image = [UIImage systemImageNamed:@"checkmark"];
    }
    cell.imageView.tintColor = SGRSecondary();
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 0) {
        _folder = _folder.stringByDeletingLastPathComponent;
        [self reload];
    } else if (indexPath.section == 1) {
        NSString *name = _folders[indexPath.row];
        _folder = _folder.length ? [_folder stringByAppendingPathComponent:name] : name;
        [self reload];
    } else if (indexPath.row == 0) {
        [self newFolder];
    } else {
        [self moveHere];
    }
}
@end

#pragma mark - SGRLocalInfoSheetRow

@implementation SGRLocalInfoSheetRow {
    UIImageView *_glyph;
    UILabel *_word;
}

- (instancetype)initWithHeading:(NSString *)heading uri:(NSString *)uri menu:(UIViewController *)menu {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _heading = [heading copy];
    _uri = [uri copy];
    _menu = menu;
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"info.circle"]];
    _glyph.tintColor = SGRSecondary();
    _word = CellLabel(UIFontTextStyleBody, UIFontWeightMedium, SGRPrimary());
    _word.text = heading;
    [self addSubview:_glyph];
    [self addSubview:_word];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)tapped {
    UIViewController *owner = nil;
    for (UIResponder *responder = self; responder && !owner; responder = responder.nextResponder)
        if ([responder isKindOfClass:UIViewController.class]) owner = (UIViewController *)responder;
    if (_menu && owner) [owner presentViewController:_menu animated:YES completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _glyph.frame = CGRectMake(SGRSideMargin, (bounds.size.height - 24) / 2, 24, 24);
    _word.frame = CGRectMake(CGRectGetMaxX(_glyph.frame) + 12, 0,
                             MAX(0, bounds.size.width - CGRectGetMaxX(_glyph.frame) - 12 - SGRSideMargin), bounds.size.height);
}
@end

#pragma mark - SGRLTagsCapsule

// Chroma gives it no methods of its own; it is the tags button a row draws, kept as its own class.
@implementation SGRLTagsCapsule
@end

#pragma mark - SGRLTagsWatcher

@implementation SGRLTagsWatcher {
    NSString *_lastURI;
}

+ (void)start {
    static SGRLTagsWatcher *watcher;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        watcher = [SGRLTagsWatcher new];
        SGAddPlayerStateObserver(watcher);
    });
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSString *URI = SGURIString(state.track.URI) ?: @"";
    if (![URI hasPrefix:@"spotify:local:"]) return;
    if ([URI isEqualToString:_lastURI]) return;
    _lastURI = URI;
    if (!SGLocalFilesDeferredOn()) {
        [[NSNotificationCenter defaultCenter] postNotificationName: SGRLTagsChangedNotification object:nil];
        return;
    }
    [[SGLocalLibrary shared] reload:^{
        [[NSNotificationCenter defaultCenter] postNotificationName:SGRLTagsChangedNotification object:nil];
    }];
}
@end

#pragma mark - SGRLTile

@implementation SGRLTile

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _cover = [[SGRLImageView alloc] initWithFrame:CGRectZero];
    _cover.layer.cornerRadius = SGRRadiusCover;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _title = CellLabel(UIFontTextStyleSubheadline, UIFontWeightSemibold, SGRPrimary());
    _artist = CellLabel(UIFontTextStyleCaption1, UIFontWeightRegular, SGRSecondary());
    for (UIView *view in @[ _cover, _title, _artist ]) [self addSubview:view];
    return self;
}

- (void)showAlbum:(SGLocalAlbum *)album points:(double)points {
    [_cover showAlbum:album points:points];
    _title.text = album.title;
    _artist.text = album.artist;
    _requested = YES;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6 : 1;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat side = MIN(bounds.size.width, bounds.size.height - 34);
    _cover.frame = CGRectMake(0, 0, side, side);
    _title.frame = CGRectMake(0, side + 4, bounds.size.width, 18);
    _artist.frame = CGRectMake(0, side + 22, bounds.size.width, 14);
}
@end

#pragma mark - SGRLAlbumsCell

@implementation SGRLAlbumsCell {
    NSMutableArray<SGRLTile *> *_tiles;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    _tiles = [NSMutableArray array];
    _columns = 2;
    self.contentView.clipsToBounds = NO;
    return self;
}

+ (CGFloat)tileWidthForWidth:(CGFloat)width columns:(NSUInteger)columns {
    columns = MAX(1, columns);
    CGFloat usable = width - 2 * SGRSideMargin - (columns - 1) * SGRGrid;
    return floor(usable / columns);
}

+ (CGFloat)heightForWidth:(CGFloat)width columns:(NSUInteger)columns albums:(NSUInteger)albums {
    NSUInteger rows = (NSUInteger)ceil((double)albums / MAX(1, columns));
    return rows * ([self tileWidthForWidth:width columns:columns] + 38) + 8;
}

- (void)setAlbums:(NSArray<SGLocalAlbum *> *)albums {
    _albums = albums;
    for (SGRLTile *tile in _tiles) [tile removeFromSuperview];
    [_tiles removeAllObjects];
    for (NSUInteger i = 0; i < albums.count; i++) {
        SGRLTile *tile = [[SGRLTile alloc] initWithFrame:CGRectZero];
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:tile];
        [_tiles addObject:tile];
    }
    [self setNeedsLayout];
}

- (void)tapped:(SGRLTile *)tile {
    NSUInteger index = [_tiles indexOfObject:tile];
    if (index != NSNotFound && index < _albums.count && self.open) self.open(_albums[index]);
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.albums = @[];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    CGFloat side = [SGRLAlbumsCell tileWidthForWidth:width columns:_columns];
    for (NSUInteger i = 0; i < _tiles.count; i++) {
        NSUInteger column = i % _columns, row = i / _columns;
        _tiles[i].frame = CGRectMake(SGRSideMargin + column * (side + SGRGrid), row * (side + 38),
                                    side, side + 34);
        if (i < _albums.count) [_tiles[i] showAlbum:_albums[i] points:side];
    }
}
@end

#pragma mark - SGRLShelfCell

@implementation SGRLShelfCell {
    UIScrollView *_scroll;
    NSMutableArray<SGRLTile *> *_tiles;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    _scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    _scroll.showsHorizontalScrollIndicator = NO;
    _scroll.clipsToBounds = NO;
    [self.contentView addSubview:_scroll];
    _tiles = [NSMutableArray array];
    _showsYear = YES;
    return self;
}

- (void)setAlbums:(NSArray<SGLocalAlbum *> *)albums {
    _albums = albums;
    for (SGRLTile *tile in _tiles) [tile removeFromSuperview];
    [_tiles removeAllObjects];
    for (NSUInteger i = 0; i < albums.count; i++) {
        SGRLTile *tile = [[SGRLTile alloc] initWithFrame:CGRectZero];
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [_scroll addSubview:tile];
        [_tiles addObject:tile];
    }
    [self setNeedsLayout];
}

- (void)tapped:(SGRLTile *)tile {
    NSUInteger index = [_tiles indexOfObject:tile];
    if (index != NSNotFound && index < _albums.count && self.open) self.open(_albums[index]);
}

- (void)prepareForReuse {
    [super prepareForReuse];
    self.albums = @[];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    _scroll.frame = bounds;
    CGFloat side = MAX(60, bounds.size.height - 38), x = 0;
    for (NSUInteger i = 0; i < _tiles.count; i++) {
        _tiles[i].frame = CGRectMake(x, 0, side, bounds.size.height - 4);
        if (i < _albums.count) [_tiles[i] showAlbum:_albums[i] points:side];
        if (_showsYear && _albums[i].year > 0) _tiles[i].artist.text = [NSString stringWithFormat:@"%ld · %@", (long)_albums[i].year, _albums[i].artist];
        x += side + SGRGrid;
    }
    _scroll.contentSize = CGSizeMake(MAX(0, x - SGRGrid), bounds.size.height);
}
@end

#pragma mark - SGRLArtistCell

@implementation SGRLArtistCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    _photo = [[SGRLImageView alloc] initWithFrame:CGRectZero];
    _photo.layer.cornerRadius = 22;
    _photo.clipsToBounds = YES;
    _name = CellLabel(UIFontTextStyleBody, UIFontWeightMedium, SGRPrimary());
    _count = CellLabel(UIFontTextStyleFootnote, UIFontWeightRegular, SGRSecondary());
    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = SGRTertiary();
    for (UIView *view in @[ _photo, _name, _count, _chevron ]) [self.contentView addSubview:view];
    return self;
}

- (void)showArtist:(SGLocalArtist *)artist {
    _name.text = artist.name;
    _count.text = [NSString stringWithFormat:@"%lu songs · %lu albums", (unsigned long)artist.songs.count, (unsigned long)artist.albums.count];
    [_photo showArtist:artist points:44];
    [self setNeedsLayout];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [_photo clear];
    _name.text = nil;
    _count.text = nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    _photo.frame = CGRectMake(SGRSideMargin, (bounds.size.height - 44) / 2, 44, 44);
    _chevron.frame = CGRectMake(bounds.size.width - SGRSideMargin - 8, (bounds.size.height - 16) / 2, 8, 16);
    _name.frame = CGRectMake(CGRectGetMaxX(_photo.frame) + 12, 10, CGRectGetMinX(_chevron.frame) - 12 - CGRectGetMaxX(_photo.frame) - 12, 22);
    _count.frame = CGRectMake(CGRectGetMinX(_name.frame), bounds.size.height - 30, _name.frame.size.width, 18);
}
@end

#pragma mark - SGRLSuggestCell

@implementation SGRLSuggestCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    [self clearChrome];
    _cover = [[SGRLImageView alloc] initWithFrame:CGRectZero];
    _cover.layer.cornerRadius = SGRRadiusThumb;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _title = CellLabel(UIFontTextStyleBody, UIFontWeightMedium, SGRPrimary());
    _detail = CellLabel(UIFontTextStyleFootnote, UIFontWeightRegular, SGRSecondary());
    _found = CellLabel(UIFontTextStyleCaption2, UIFontWeightRegular, SGRTertiary());
    _review = [UIButton buttonWithType:UIButtonTypeSystem];
    [_review setTitle:@"Review" forState:UIControlStateNormal];
    [_review addTarget:self action:@selector(tappedReview) forControlEvents:UIControlEventTouchUpInside];
    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _spinner.hidesWhenStopped = YES;
    for (UIView *view in @[ _cover, _title, _detail, _found, _review, _spinner ]) [self.contentView addSubview:view];
    return self;
}

- (void)showMatch:(SGLocalMatch *)match forSong:(SGLocalSong *)song {
    [_cover showSong:song points:kArt];
    _title.text = match.title ?: song.title;
    _detail.text = match ? [NSString stringWithFormat:@"%@ · %@", match.artist ?: @"", match.album ?: @""] : song.artist;
    _found.text = match ? [NSString stringWithFormat:@"%@ · %@", match.source ?: @"", match.catalogID ?: @""] : @"No match found";
    _review.hidden = match == nil;
    [self setNeedsLayout];
}

- (void)tappedReview { if (self.reviewTapped) self.reviewTapped(); }

- (void)prepareForReuse {
    [super prepareForReuse];
    [_cover showSong:nil points:kArt];
    _title.text = nil;
    _detail.text = nil;
    _found.text = nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    _cover.frame = CGRectMake(SGRSideMargin, (bounds.size.height - kArt) / 2, kArt, kArt);
    CGFloat textX = CGRectGetMaxX(_cover.frame) + 12;
    CGFloat right = bounds.size.width - SGRSideMargin - 72;
    _title.frame = CGRectMake(textX, 8, MAX(0, right - textX), 22);
    _detail.frame = CGRectMake(textX, 30, MAX(0, right - textX), 18);
    _found.frame = CGRectMake(textX, bounds.size.height - 26, MAX(0, right - textX), 16);
    _review.frame = CGRectMake(bounds.size.width - SGRSideMargin - 64, (bounds.size.height - 30) / 2, 64, 30);
    _spinner.center = _review.center;
}
@end

#pragma mark - SGRLReview

@implementation SGRLReview {
    NSUInteger _index;
    NSArray *_rows;
    UIStackView *_stack;
    UIButton *_primary;
    UIButton *_decline;
    UIButton *_others;
    UILabel *_note;
    UILabel *_titleLabel;
    UILabel *_currentTitle;
    UILabel *_currentLine;
    SGRLImageView *_currentCover;
    BOOL _saving;
    BOOL _finished;
    UIActivityIndicatorView *_spinner;
}

- (instancetype)initWithSong:(SGLocalSong *)song matches:(NSArray<SGLocalMatch *> *)matches {
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    _song = song;
    _matches = [matches copy] ?: @[];
    _index = 0;
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    self.title = @"Review Tags";
    return self;
}

- (SGLocalMatch *)match {
    if (_index >= _matches.count) return nil;
    return _matches[_index];
}

- (NSUInteger)mask {
    return _index < 64 ? ((NSUInteger)1 << _index) : 0;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = SGRNeutralField();

    _stack = [[UIStackView alloc] init];
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.alignment = UIStackViewAlignmentCenter;
    _stack.spacing = 12;
    _stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_stack];
    [NSLayoutConstraint activateConstraints:@[
        [_stack.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor constant:24],
        [_stack.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor constant:-24],
        [_stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:24],
    ]];

    _titleLabel = CellLabel(UIFontTextStyleTitle2, UIFontWeightBold, SGRPrimary());
    _titleLabel.text = @"Review Tags";
    _currentCover = [[SGRLImageView alloc] initWithFrame:CGRectZero];
    _currentCover.layer.cornerRadius = SGRRadiusArtwork;
    _currentCover.layer.cornerCurve = kCACornerCurveContinuous;
    _currentTitle = CellLabel(UIFontTextStyleHeadline, UIFontWeightSemibold, SGRPrimary());
    _currentLine = CellLabel(UIFontTextStyleSubheadline, UIFontWeightRegular, SGRSecondary());
    _currentTitle.textAlignment = NSTextAlignmentCenter;
    _currentLine.textAlignment = NSTextAlignmentCenter;
    _note = CellLabel(UIFontTextStyleFootnote, UIFontWeightRegular, SGRTertiary());
    _note.numberOfLines = 0;
    _note.textAlignment = NSTextAlignmentCenter;

    _primary = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *filled = [UIButtonConfiguration filledButtonConfiguration];
    filled.title = @"Use This Match";
    filled.baseBackgroundColor = SGRPrimary();
    filled.baseForegroundColor = UIColor.blackColor;
    _primary.configuration = filled;
    [_primary addTarget:self action:@selector(replace) forControlEvents:UIControlEventTouchUpInside];

    _others = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *tinted = [UIButtonConfiguration tintedButtonConfiguration];
    tinted.title = @"Choose Another";
    tinted.baseForegroundColor = SGRPrimary();
    tinted.baseBackgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _others.configuration = tinted;
    [_others addTarget:self action:@selector(chooseOther) forControlEvents:UIControlEventTouchUpInside];

    _decline = [UIButton buttonWithType:UIButtonTypeSystem];
    [_decline setTitle:@"Skip" forState:UIControlStateNormal];
    [_decline setTitleColor:SGRSecondary() forState:UIControlStateNormal];
    [_decline addTarget:self action:@selector(decline) forControlEvents:UIControlEventTouchUpInside];

    _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _spinner.hidesWhenStopped = YES;

    for (UIView *view in @[ _titleLabel, _currentCover, _currentTitle, _currentLine, _note, _primary, _others, _decline, _spinner ])
        [_stack addArrangedSubview:view];
    [NSLayoutConstraint activateConstraints:@[
        [_currentCover.widthAnchor constraintEqualToConstant:96],
        [_currentCover.heightAnchor constraintEqualToConstant:96],
        [_primary.widthAnchor constraintEqualToAnchor:_stack.widthAnchor],
        [_primary.heightAnchor constraintEqualToConstant:SGRActionHeight],
        [_others.widthAnchor constraintEqualToAnchor:_stack.widthAnchor],
        [_others.heightAnchor constraintEqualToConstant:SGRActionHeight],
    ]];
    [self buildContent];
    [self selectionChanged];
}

- (void)buildContent {
    SGLocalSong *song = _song;
    _currentTitle.text = song.title;
    _currentLine.text = [NSString stringWithFormat:@"%@ · %@", song.artist, song.albumTitle];
    [_currentCover showSong:song points:96];
}

- (void)selectionChanged {
    SGLocalMatch *match = [self match];
    if (match) {
        _currentTitle.text = match.title ?: _song.title;
        _currentLine.text = [NSString stringWithFormat:@"%@ · %@", match.artist ?: @"", match.album ?: @""];
        _note.text = [NSString stringWithFormat:@"%@ · %ld", match.source ?: @"", (long)_matches.count];
    } else {
        _currentTitle.text = _song.title;
        _currentLine.text = _song.artist;
        _note.text = @"No match found.";
    }
    _primary.enabled = match != nil;
    _others.hidden = _matches.count < 2;
}

- (void)chooseOther {
    if (_matches.count < 2) return;
    _index = (_index + 1) % _matches.count;
    [self selectionChanged];
}

- (void)decline { [self finish:NO]; }

- (void)close { [self finish:NO]; }

- (void)replace {
    SGLocalMatch *match = [self match];
    if (!match || _saving) return;
    _saving = YES;
    [_spinner startAnimating];
    _primary.enabled = NO;
    SGLocalSong *song = _song;
    NSURL *coverURL = match.coverURL;
    __weak SGRLReview *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        SGLocalTags *tags = [SGLocalTags tagsForFile:song.file];
        if (match.title.length) tags.title = match.title;
        if (match.artist.length) tags.artist = match.artist;
        if (match.album.length) tags.album = match.album;
        if (match.albumArtist.length) tags.albumArtist = match.albumArtist;
        if (match.genre.length) tags.genre = match.genre;
        if (match.year) tags.year = match.year;
        if (match.track) tags.trackNumber = match.track;
        if (match.trackCount) tags.trackCount = match.trackCount;
        if (match.disc) tags.discNumber = match.disc;
        NSData *cover = coverURL ? [NSData dataWithContentsOfURL:coverURL] : nil;
        SGLocalSaveItem *item = [SGLocalInfoEditor saveTags:tags cover:cover forSong:song];
        dispatch_async(dispatch_get_main_queue(), ^{
            SGRLReview *strongSelf = weakSelf;
            if (!strongSelf) return;
            [strongSelf->_spinner stopAnimating];
            strongSelf->_saving = NO;
            [strongSelf finish:item.error == nil];
        });
    });
}

- (void)finish:(BOOL)replaced {
    if (_finished) return;
    _finished = YES;
    if (self.done) self.done(replaced);
    if (self.navigationController) [self.navigationController popViewControllerAnimated:YES];
    else [self dismissViewControllerAnimated:YES completion:nil];
}
@end

#pragma mark - SGRLikedArtistWeakView

@implementation SGRLikedArtistWeakView
@end

#pragma mark - SGRLikedArtistHero

@implementation SGRLikedArtistHero {
    id _pull;
    UIView *_backdrop;
    UIView *_page;
    UIImageView *_picture;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.clipsToBounds = YES;
    _backdrop = [[UIView alloc] initWithFrame:self.bounds];
    _backdrop.backgroundColor = SGRNeutralField();
    _picture = [[UIImageView alloc] initWithFrame:CGRectZero];
    _picture.contentMode = UIViewContentModeScaleAspectFill;
    _picture.clipsToBounds = YES;
    _picture.hidden = YES;
    [_backdrop addSubview:_picture];
    [self addSubview:_backdrop];
    _page = [[UIView alloc] initWithFrame:self.bounds];
    [self addSubview:_page];
    return self;
}

- (UIView *)backdrop { return _backdrop; }
- (void)setBackdrop:(UIView *)backdrop {
    [_backdrop removeFromSuperview];
    _backdrop = backdrop;
    if (backdrop) [self insertSubview:backdrop atIndex:0];
}
- (UIView *)page { return _page; }
- (void)setPage:(UIView *)page {
    [_page removeFromSuperview];
    _page = page;
    if (page) [self addSubview:page];
    [self setNeedsLayout];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self followPull];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat pull = [self pull];
    _backdrop.frame = CGRectMake(0, -MAX(0, pull), self.bounds.size.width, self.bounds.size.height + MAX(0, pull));
    _picture.frame = _backdrop.bounds;
    _page.frame = self.bounds;
}

- (CGFloat)pull {
    UIView *view = self.superview;
    while (view && ![view isKindOfClass:UIScrollView.class]) view = view.superview;
    if (![view isKindOfClass:UIScrollView.class]) return 0;
    return -((UIScrollView *)view).contentOffset.y;
}

- (void)followPull {
    CGFloat pull = [self pull];
    if (pull <= 0) {
        [self updateMotion];
        return;
    }
    _backdrop.frame = CGRectMake(0, -pull, self.bounds.size.width, self.bounds.size.height + pull);
    _picture.frame = _backdrop.bounds;
    [self updateMotion];
}

// The picture grows a little as it is pulled and fades as the page scrolls away.
- (void)updateMotion {
    CGFloat pull = MAX(0, [self pull]);
    CGFloat away = MAX(0, -[self pull]);
    _picture.transform = CGAffineTransformMakeScale(1 + MIN(pull, 300) / 600, 1 + MIN(pull, 300) / 600);
    _backdrop.alpha = MAX(0.15, 1 - away / 300);
}

// Takes the first picture the page drew as the backdrop's, so the hero needs no separate art feed.
- (void)showPicture {
    UIImage *image = [self imageIn:_page];
    _picture.image = image;
    _picture.hidden = image == nil;
}

- (UIImage *)imageIn:(UIView *)view {
    if ([view isKindOfClass:SGRLImageView.class] && ((SGRLImageView *)view).image) return ((SGRLImageView *)view).image;
    for (UIView *sub in view.subviews) {
        UIImage *image = [self imageIn:sub];
        if (image) return image;
    }
    return nil;
}
@end
