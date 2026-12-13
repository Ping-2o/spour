#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/LocalFiles/LocalArtwork.h"
#import "Shared/LocalFiles/LocalFiles.h"
#import "Shared/LocalFiles/LocalImporter.h"
#import "Shared/Navigation/Links.h"
#import "LocalFiles.h"
#import "LocalCells.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static const CGFloat kRowHeight = 56;
static const CGFloat kArtSide = 44;

static UILabel *SGRLLabel(UIFontTextStyle style, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = SGRFont(style, weight, UIContentSizeCategoryExtraExtraLarge);
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

#pragma mark - row

@implementation SGRLRow
@end

#pragma mark - SGRLImageView

@implementation SGRLImageView {
    NSUInteger _token;
    UIImageView *_glyph;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.contentMode = UIViewContentModeScaleAspectFill;
    self.clipsToBounds = YES;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _placeholderSize = 20;
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note"]];
    _glyph.tintColor = SGRTertiary();
    _glyph.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_glyph];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = self.bounds.size;
    CGFloat side = MIN(_placeholderSize, MIN(size.width, size.height));
    _glyph.frame = CGRectMake((size.width - side) / 2, (size.height - side) / 2, side, side);
}

- (void)clear {
    _token = 0;
    self.image = nil;
    _glyph.hidden = NO;
}

- (void)setGlyph:(NSString *)symbol {
    _glyph.image = [UIImage systemImageNamed:symbol ?: @"music.note"];
    _glyph.hidden = NO;
}

- (void)take:(UIImage *)image token:(NSUInteger)token {
    if (token && token == _token) return;
    _token = token;
    self.image = image;
    _glyph.hidden = image != nil;
}

- (void)showSong:(SGLocalSong *)song points:(double)points {
    [self setGlyph:@"music.note"];
    if (!song) return;
    UIImage *image = SGLocalCoverImage(song, CGSizeMake(points, points));
    [self take:image token:(NSUInteger)(uintptr_t)(__bridge void *)song];
}

- (void)showAlbum:(SGLocalAlbum *)album points:(double)points {
    [self setGlyph:@"square.stack"];
    SGLocalSong *song = album.coverSong;
    if (!song) return;
    UIImage *image = SGLocalCoverImage(song, CGSizeMake(points, points));
    [self take:image token:(NSUInteger)(uintptr_t)(__bridge void *)song];
}

- (void)showArtist:(SGLocalArtist *)artist points:(double)points {
    [self setGlyph:@"person"];
    for (SGLocalSong *song in artist.songs) {
        UIImage *image = SGLocalCoverImage(song, CGSizeMake(points, points));
        if (image) { [self take:image token:(NSUInteger)(uintptr_t)(__bridge void *)song]; return; }
    }
}
@end

#pragma mark - SGRLCell

@implementation SGRLCell {
    SGRLImageView *_cover;
    UIImageView *_symbol;
    UILabel *_title;
    UILabel *_detail;
    UIImageView *_chevron;
    CGFloat _lineFrom;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    self = [super initWithStyle:style reuseIdentifier:reuseIdentifier];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;

    _cover = [[SGRLImageView alloc] initWithFrame:CGRectZero];
    _cover.layer.cornerRadius = SGRRadiusThumb;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    [self.contentView addSubview:_cover];

    _symbol = [[UIImageView alloc] initWithFrame:CGRectZero];
    _symbol.contentMode = UIViewContentModeScaleAspectFit;
    _symbol.tintColor = SGRSecondary();
    [self.contentView addSubview:_symbol];

    _title = SGRLLabel(UIFontTextStyleBody, UIFontWeightMedium, SGRPrimary());
    _detail = SGRLLabel(UIFontTextStyleFootnote, UIFontWeightRegular, SGRSecondary());
    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = SGRTertiary();
    _chevron.contentMode = UIViewContentModeScaleAspectFit;
    for (UIView *view in @[ _title, _detail, _chevron ]) [self.contentView addSubview:view];

    _line = [UIView new];
    _line.backgroundColor = SGRHairline();
    [self.contentView addSubview:_line];
    return self;
}

- (void)placeLineFrom:(double)x {
    _lineFrom = x;
    [self setNeedsLayout];
}

- (void)clearChrome {
    _cover.hidden = YES;
    _symbol.hidden = YES;
    _title.hidden = YES;
    _detail.hidden = YES;
    _chevron.hidden = YES;
    _line.hidden = YES;
}

- (void)showRow:(SGRLRow *)row {
    _title.text = row.title;
    _detail.text = row.detail;
    _detail.hidden = row.detail.length == 0;
    BOOL chevron = row.kind == SGRLRowKindFolder || row.kind == SGRLRowKindAlbum || row.kind == SGRLRowKindArtist;
    _chevron.hidden = !chevron;

    _cover.hidden = NO;
    _symbol.hidden = YES;
    switch (row.kind) {
        case SGRLRowKindSong: [_cover showSong:row.object points:kArtSide]; break;
        case SGRLRowKindAlbum: [_cover showAlbum:row.object points:kArtSide]; break;
        case SGRLRowKindArtist: [_cover showArtist:row.object points:kArtSide]; break;
        case SGRLRowKindFolder:
            _cover.hidden = YES;
            _symbol.hidden = NO;
            _symbol.image = [UIImage systemImageNamed:@"folder"];
            break;
        case SGRLRowKindAction:
            _cover.hidden = YES;
            _symbol.hidden = NO;
            _symbol.image = [UIImage systemImageNamed:row.symbol ?: @"ellipsis"];
            break;
        case SGRLRowKindNote:
            _cover.hidden = YES;
            _title.textColor = SGRSecondary();
            _title.textAlignment = NSTextAlignmentNatural;
            break;
        default:
            _cover.hidden = YES;
            _symbol.hidden = NO;
            _symbol.image = [UIImage systemImageNamed:row.symbol ?: @"music.note"];
            break;
    }
    if (row.kind != SGRLRowKindNote) _title.textColor = SGRPrimary();
    [self setNeedsLayout];
}

- (void)prepareForReuse {
    [super prepareForReuse];
    [_cover clear];
    _title.text = nil;
    _detail.text = nil;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    CGFloat height = bounds.size.height, width = bounds.size.width;
    CGFloat side = MIN(kArtSide, height - 12);
    CGFloat x = SGRSideMargin;

    _cover.frame = CGRectMake(x, (height - side) / 2, side, side);
    _symbol.frame = CGRectMake(x + 10, (height - 24) / 2, 24, 24);
    CGFloat textX = _cover.hidden ? x + 44 : CGRectGetMaxX(_cover.frame) + 12;
    CGFloat right = width - SGRSideMargin - (_chevron.hidden ? 0 : 20);
    _chevron.frame = CGRectMake(width - SGRSideMargin - 8, (height - 16) / 2, 8, 16);
    _title.frame = CGRectMake(textX, 10, MAX(0, right - textX), 22);
    _detail.frame = CGRectMake(textX, height - 30, MAX(0, right - textX), 18);
    _line.frame = CGRectMake(_lineFrom, height - 0.5, MAX(0, width - _lineFrom), 0.5);
}
@end

#pragma mark - the small library pieces

@implementation SGRLibraryCardCover
+ (instancetype)coverOfView:(UIView *)view {
    SGRLibraryCardCover *cover = [SGRLibraryCardCover new];
    cover.view = view;
    return cover;
}
@end

@implementation SGRLibraryClearChips
- (instancetype)init {
    self = [super init];
    if (self) _views = [NSHashTable weakObjectsHashTable];
    return self;
}
@end

@implementation SGRLibraryPreviewCard

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = SGRElevated(SGRNeutralField());
    self.layer.cornerRadius = SGRRadiusCard;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    return self;
}

- (void)addRow:(UIView *)row at:(double)y {
    row.frame = CGRectMake(SGRGrid, y, MAX(0, self.bounds.size.width - 2 * SGRGrid), 20);
    [self addSubview:row];
}

- (void)show:(BOOL)shown {
    self.hidden = !shown;
    self.alpha = shown ? 1 : 0;
}
@end

@implementation SGRLibraryRowLabel

- (void)setFont:(UIFont *)font {
    [super setFont:SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryExtraExtraLarge)];
}

- (void)setText:(NSString *)text {
    [super setText:text];
    self.lineBreakMode = NSLineBreakByTruncatingTail;
}

- (void)setAttributedText:(NSAttributedString *)text {
    [super setAttributedText:text];
    self.lineBreakMode = NSLineBreakByTruncatingTail;
}
@end

#pragma mark - SGRLHeader

@implementation SGRLHeader {
    NSInteger _kind;
    BOOL _fullCover;
    __weak SGRLHeroHost *_host;
    SGRLImageView *_artwork;
    UILabel *_title;
    UILabel *_creatorLabel;
    UILabel *_line;
    SGRLSource *_play;
    SGRLSource *_shuffle;
    SGRLSource *_queue;
    SGRLSource *_creator;
    UIColor *_pageColor;
    UIImage *_picture;
    BOOL _buttonsShown;
}

- (instancetype)initWithKind:(NSInteger)kind {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _kind = kind;
    self.clipsToBounds = YES;
    _artwork = [[SGRLImageView alloc] initWithFrame:CGRectZero];
    _artwork.layer.cornerRadius = SGRRadiusCover;
    _artwork.layer.cornerCurve = kCACornerCurveContinuous;
    _artwork.placeholderSize = 36;
    _title = SGRLLabel(UIFontTextStyleTitle2, UIFontWeightBold, SGRPrimary());
    _creatorLabel = SGRLLabel(UIFontTextStyleSubheadline, UIFontWeightRegular, SGRSecondary());
    _line = SGRLLabel(UIFontTextStyleFootnote, UIFontWeightRegular, SGRTertiary());
    for (UIView *view in @[ _artwork, _title, _creatorLabel, _line ]) [self addSubview:view];
    return self;
}

- (BOOL)playable { return _buttonsShown; }
- (void)setPlayable:(BOOL)playable { if (playable) [self showButtons]; }
- (BOOL)readsCover { return _fullCover; }
- (UIColor *)pageColor { return _pageColor; }
- (void)setPageColor:(UIColor *)color { [self takeColor:color]; }

- (void)showButtons {
    if (_buttonsShown) return;
    _buttonsShown = YES;
    _play = [[SGRLSource alloc] initWithSymbol:@"play.fill" word:@"Play"];
    _shuffle = [[SGRLSource alloc] initWithSymbol:@"shuffle" word:@"Shuffle"];
    _queue = [[SGRLSource alloc] initWithSymbol:@"text.line.first.and.arrowtriangle.forward" word:@"Queue"];
    __weak SGRLHeader *weakSelf = self;
    _play.tapped = ^{ if (weakSelf.playTapped) weakSelf.playTapped(); };
    _shuffle.tapped = ^{ if (weakSelf.shuffleTapped) weakSelf.shuffleTapped(); };
    _queue.tapped = ^{ if (weakSelf.queueTapped) weakSelf.queueTapped(); };
    for (SGRLSource *source in @[ _play, _shuffle, _queue ]) [self addSubview:source];
    [self setNeedsLayout];
}

- (void)showTitle:(NSString *)title creator:(NSString *)creator line:(NSString *)line {
    _title.text = title;
    _creatorLabel.text = creator;
    _line.text = line;
    _creatorLabel.hidden = creator.length == 0;
    _line.hidden = line.length == 0;
    [self setNeedsLayout];
}

- (void)takeColor:(UIColor *)color {
    _pageColor = color;
    self.backgroundColor = [color colorWithAlphaComponent:0.22];
    if (self.colorChanged) self.colorChanged();
}

- (void)showCover:(UIImage *)cover {
    [_artwork take:cover token:(NSUInteger)(uintptr_t)(__bridge void *)cover];
}

- (void)showAtHand:(id)hand {
}

- (void)showPicture:(UIImage *)picture pageColor:(UIColor *)color {
    _picture = picture;
    [self showCover:picture];
    if (color) [self takeColor:color];
}

- (void)playMotion:(id)motion {
}

- (CGFloat)titleTop { return 16; }
- (CGFloat)titleBottom { return 16 + 60; }

- (CGFloat)heightForWidth:(CGFloat)width {
    return 128;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat margin = SGRSideMargin;
    CGFloat side = MIN(96, bounds.size.height - 2 * SGRGrid);
    _artwork.frame = CGRectMake(margin, (bounds.size.height - side) / 2, side, side);
    CGFloat textX = CGRectGetMaxX(_artwork.frame) + SGRGrid * 2;
    CGFloat textWidth = MAX(0, bounds.size.width - textX - margin);

    _title.frame = CGRectMake(textX, 20, textWidth, 30);
    _creatorLabel.frame = CGRectMake(textX, 52, textWidth, 20);
    _line.frame = CGRectMake(textX, 74, textWidth, 18);

    CGFloat y = bounds.size.height - 38;
    CGFloat x = textX;
    for (SGRLSource *source in @[ _play ?: [NSNull null], _shuffle ?: [NSNull null], _queue ?: [NSNull null] ]) {
        if ((id)source == NSNull.null) continue;
        CGSize size = [source sizeThatFits:CGSizeMake(textWidth, 30)];
        source.frame = CGRectMake(x, y, size.width, 30);
        x += size.width + SGRGrid;
    }
}
@end

#pragma mark - SGRLHeroHost

@implementation SGRLHeroHost {
    UIView *_hero;
    UIView *_backdrop;
    UIColor *_pageColor;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _backdrop = [[UIView alloc] initWithFrame:self.bounds];
    _backdrop.backgroundColor = SGRNeutralField();
    [self addSubview:_backdrop];
    return self;
}

- (UIView *)hero { return _hero; }
- (UIView *)backdrop { return _backdrop; }
- (void)setBackdrop:(UIView *)backdrop {
    [_backdrop removeFromSuperview];
    _backdrop = backdrop;
    if (backdrop) [self insertSubview:backdrop atIndex:0];
}

- (UIColor *)pageColor { return _pageColor; }

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self followPull];
}

- (void)setPageColor:(UIColor *)pageColor {
    _pageColor = pageColor;
    _backdrop.backgroundColor = pageColor ?: SGRNeutralField();
}

- (void)setHero:(UIView *)hero {
    [_hero removeFromSuperview];
    _hero = hero;
    if (hero) [self addSubview:hero];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat pull = [self pull];
    CGRect bounds = self.bounds;
    _backdrop.frame = CGRectMake(0, -MAX(0, pull), bounds.size.width, bounds.size.height + MAX(0, pull));
    _hero.frame = bounds;
    [self followPull];
}

- (CGFloat)pull {
    UIView *view = self.superview;
    while (view && ![view isKindOfClass:UIScrollView.class]) view = view.superview;
    if (![view isKindOfClass:UIScrollView.class]) return 0;
    return -((UIScrollView *)view).contentOffset.y;
}

- (void)followPull {
    CGFloat pull = [self pull];
    if (pull <= 0) return;
    CGRect bounds = self.bounds;
    _backdrop.frame = CGRectMake(0, -pull, bounds.size.width, bounds.size.height + pull);
}
@end

#pragma mark - SGRLSearchHeader

@implementation SGRLSearchHeader

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _title = SGRLLabel(UIFontTextStyleHeadline, UIFontWeightSemibold, SGRPrimary());
    _search = [[UISearchBar alloc] initWithFrame:CGRectZero];
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.placeholder = @"Search local files";
    _search.tintColor = SGRAccent();
    _search.autocapitalizationType = UITextAutocapitalizationTypeNone;
    [self addSubview:_title];
    [self addSubview:_search];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _title.frame = CGRectMake(SGRSideMargin, 8, bounds.size.width - 2 * SGRSideMargin, 20);
    _search.frame = CGRectMake(SGRSideMargin - 8, 28, bounds.size.width - 2 * SGRSideMargin + 16, 36);
}
@end

#pragma mark - SGRLPage

@interface SGRLPage () {
    SGRLMode _mode;
    id _object;
    NSArray<SGRLRow *> *_rows;
    NSArray<SGLocalSong *> *_playSongs;
    SGRLSearchHeader *_header;
    SGRLHeader *_hero;
    SGRLHeroHost *_heroHost;
    CGFloat _heroWidth;
    BOOL _titleInBar;
    NSString *_query;
    NSMutableDictionary *_matches;
    NSMutableSet *_saved;
    NSArray *_untagged;
    BOOL _looking;
    NSInteger _sort;
}
@end

@implementation SGRLPage

- (instancetype)initWithMode:(SGRLMode)mode object:(id)object {
    self = [super initWithStyle:UITableViewStylePlain];
    if (!self) return nil;
    _mode = mode;
    _object = object;
    _rows = @[];
    _matches = [NSMutableDictionary dictionary];
    _saved = [NSMutableSet set];
    _sort = SGLocalFilesSort();
    self.hidesBottomBarWhenPushed = YES;
    return self;
}

- (NSString *)pageTitle {
    switch (_mode) {
        case SGRLModeFolder: return [(NSString *)_object lastPathComponent] ?: @"Local files";
        case SGRLModeAlbum: return [(SGLocalAlbum *)_object title] ?: @"Album";
        case SGRLModeArtist: return [(SGLocalArtist *)_object name] ?: @"Artist";
        case SGRLModeLibrary: default: return @"Local files";
    }
}

- (BOOL)hasHero { return _mode != SGRLModeLibrary; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = self.pageTitle;
    self.tableView.backgroundColor = SGRNeutralField();
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.rowHeight = kRowHeight;
    [self.tableView registerClass:SGRLCell.class forCellReuseIdentifier:@"row"];
    [self.tableView registerClass:SGRLSongCell.class forCellReuseIdentifier:@"song"];
    [self.tableView registerClass:SGRLNavCell.class forCellReuseIdentifier:@"nav"];
    [self.tableView registerClass:SGRLNoteCell.class forCellReuseIdentifier:@"note"];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(tagsChanged)
                                                 name:SGRLTagsChangedNotification object:nil];

    _hero = [[SGRLHeader alloc] initWithKind:_mode];
    __weak SGRLPage *weakSelf = self;
    _hero.playTapped = ^{ [weakSelf playAll]; };
    _hero.shuffleTapped = ^{ [weakSelf shuffleAll]; };
    _hero.queueTapped = ^{ [weakSelf queueAll:YES]; };
    _hero.creatorTapped = ^{ [weakSelf openAlbumArtist]; };
    __weak SGRLHeader *weakHero = _hero;
    _hero.colorChanged = ^{ [weakSelf takePageColor:weakHero.pageColor]; };
    if (self.hasHero) {
        [_hero showButtons];
        _heroHost = [[SGRLHeroHost alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 128)];
        if (_mode == SGRLModeArtist) {
            SGRLikedArtistHero *liked = [[SGRLikedArtistHero alloc] initWithFrame:CGRectZero];
            liked.page = _hero;
            _heroHost.hero = liked;
        } else {
            _heroHost.hero = _hero;
        }
        self.tableView.tableHeaderView = _heroHost;
    }

    _header = [[SGRLSearchHeader alloc] initWithFrame:CGRectZero];
    _header.search.delegate = self;

    [self buildBarItems];
    [self rebuild];
    [[SGLocalLibrary shared] reload:^{ [weakSelf rebuild]; }];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    __weak SGRLPage *weakSelf = self;
    [[SGLocalLibrary shared] reload:^{ [weakSelf rebuild]; }];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    if (!self.hasHero) return;
    _heroWidth = self.tableView.bounds.size.width;
    CGFloat height = [_hero heightForWidth:_heroWidth];
    if (fabs(self.tableView.tableHeaderView.frame.size.height - height) > 0.5) {
        UIView *header = self.tableView.tableHeaderView;
        header.frame = CGRectMake(0, 0, _heroWidth, height);
        self.tableView.tableHeaderView = header;
    }
}

#pragma mark bar

- (UIBarButtonItem *)barItem:(NSString *)symbol menu:(UIMenu *)menu {
    UIBarButtonItem *item = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:symbol] menu:menu];
    item.tintColor = SGRPrimary();
    return item;
}

- (void)buildBarItems {
    __weak SGRLPage *weakSelf = self;
    UIMenu *add = [UIMenu menuWithTitle:@"" children:@[
        [UIAction actionWithTitle:@"Choose Files…" image:[UIImage systemImageNamed:@"doc"] identifier:nil
                           handler:^(UIAction *action) { [weakSelf importFiles:NO]; }],
        [UIAction actionWithTitle:@"Choose Folder…" image:[UIImage systemImageNamed:@"folder"] identifier:nil
                           handler:^(UIAction *action) { [weakSelf importFiles:YES]; }],
        [UIAction actionWithTitle:@"Import Spotify data…" image:[UIImage systemImageNamed:@"square.and.arrow.down"] identifier:nil
                           handler:^(UIAction *action) { [weakSelf importSpotifyData]; }],
    ]];
    NSArray *sortNames = @[ @"Title", @"Artist", @"Album", @"Recently added" ];
    NSMutableArray<UIAction *> *sorts = [NSMutableArray array];
    for (NSUInteger i = 0; i < sortNames.count; i++) {
        UIAction *action = [UIAction actionWithTitle:sortNames[i] image:nil identifier:nil handler:^(UIAction *a) {
            SGSetInt(SGKeyLocalFilesSort, (NSInteger)i);
            SGRLPage *page = weakSelf;
            if (page) page->_sort = (NSInteger)i;
            [page rebuild];
        }];
        action.state = (NSInteger)i == _sort ? UIMenuElementStateOn : UIMenuElementStateOff;
        [sorts addObject:action];
    }
    UIMenu *sort = [UIMenu menuWithTitle:@"Sort" children:sorts];
    UIBarButtonItem *settings = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"gearshape"]
                                                                style:UIBarButtonItemStylePlain
                                                               target:self
                                                               action:@selector(openSettings)];
    settings.tintColor = SGRPrimary();

    NSMutableArray<UIBarButtonItem *> *items = [NSMutableArray arrayWithArray:@[
        [self barItem:@"plus" menu:add],
        [self barItem:@"arrow.up.arrow.down" menu:sort],
        settings,
    ]];
    if (_mode == SGRLModeFolder) {
        NSString *path = _object;
        UIMenu *folder = [UIMenu menuWithTitle:@"" children:@[
            [UIAction actionWithTitle:@"Rename Folder…" image:[UIImage systemImageNamed:@"pencil"] identifier:nil
                               handler:^(UIAction *action) { [weakSelf renameFolder:path]; }],
            [UIAction actionWithTitle:@"Delete Folder…" image:[UIImage systemImageNamed:@"trash"] identifier:nil
                               handler:^(UIAction *action) { [weakSelf deleteFolder:path pop:YES]; }],
        ]];
        [items insertObject:[self barItem:@"ellipsis.circle" menu:folder] atIndex:0];
    }
    self.navigationItem.rightBarButtonItems = items;
}

- (void)openSettings {
    SGShowPage(self, SGRLLocalFilesSettingsPage());
}

- (void)importFiles:(BOOL)folder {
    if (folder) {
        SGRLImporter *importer = [SGRLImporter new];
        importer.destination = _mode == SGRLModeFolder ? (NSString *)_object : @"";
        importer.host = self;
        objc_setAssociatedObject(self, "sgrl-importer", importer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [importer chooseFolderFrom:self];
    } else {
        SGRLLocalFilesImport(self, _mode == SGRLModeFolder ? (NSString *)_object : @"");
    }
}

- (void)importSpotifyData {
    SGRLImporter *importer = [SGRLImporter new];
    importer.destination = _mode == SGRLModeFolder ? (NSString *)_object : @"";
    importer.host = self;
    objc_setAssociatedObject(self, "sgrl-importer", importer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [importer chooseFiles:YES from:self];
}

#pragma mark content

- (void)rebuild {
    SGLocalLibrary *library = [SGLocalLibrary shared];
    NSMutableArray<SGRLRow *> *rows = [NSMutableArray array];
    NSArray<SGLocalSong *> *songs = nil;
    NSString *folder = _mode == SGRLModeFolder ? (NSString *)_object : @"";

    if (_mode == SGRLModeLibrary || _mode == SGRLModeFolder) {
        SGLocalFolderListing *listing = [library listFolder:folder];
        NSMutableArray<SGLocalAlbum *> *albums = [NSMutableArray array];
        NSMutableArray<SGLocalArtist *> *artists = [NSMutableArray array];
        if (_mode == SGRLModeLibrary) {
            albums = [[library albumsMatching:_query ?: @""] mutableCopy];
            artists = [[library artistsMatching:_query ?: @""] mutableCopy];
        }
        songs = _mode == SGRLModeLibrary ? [library songsMatching:_query ?: @""]
                                         : (_query.length ? [library songsMatching:_query] : listing.songs);

        for (NSString *name in listing.folders) {
            SGRLRow *row = [SGRLRow new];
            row.kind = SGRLRowKindFolder;
            row.title = name;
            NSString *path = folder.length ? [folder stringByAppendingPathComponent:name] : name;
            row.detail = [NSString stringWithFormat:@"%lu", (unsigned long)[library songCountUnder:path]];
            row.object = path;
            [rows addObject:row];
        }
        for (SGLocalAlbum *album in albums) {
            SGRLRow *row = [SGRLRow new];
            row.kind = SGRLRowKindAlbum;
            row.title = album.title;
            row.detail = [NSString stringWithFormat:@"%@ · %lu", album.artist, (unsigned long)album.songs.count];
            row.object = album;
            [rows addObject:row];
        }
        for (SGLocalArtist *artist in artists) {
            SGRLRow *row = [SGRLRow new];
            row.kind = SGRLRowKindArtist;
            row.title = artist.name;
            row.detail = [NSString stringWithFormat:@"%lu songs", (unsigned long)artist.songs.count];
            row.object = artist;
            [rows addObject:row];
        }
    } else if (_mode == SGRLModeAlbum) {
        songs = [(SGLocalAlbum *)_object songs];
    } else if (_mode == SGRLModeArtist) {
        SGLocalArtist *artist = _object;
        for (SGLocalAlbum *album in artist.albums) {
            SGRLRow *row = [SGRLRow new];
            row.kind = SGRLRowKindAlbum;
            row.title = album.title;
            row.detail = [NSString stringWithFormat:@"%lu songs", (unsigned long)album.songs.count];
            row.object = album;
            [rows addObject:row];
        }
        songs = artist.songs;
    }

    songs = [songs sortedArrayUsingComparator:^NSComparisonResult(SGLocalSong *a, SGLocalSong *b) {
        switch (_sort) {
            case SGLocalSortArtist: return [a.artist localizedCaseInsensitiveCompare:b.artist];
            case SGLocalSortAlbum: return [a.albumTitle localizedCaseInsensitiveCompare:b.albumTitle];
            case SGLocalSortRecent: return [b.added compare:a.added];
            default: return [a.title localizedCaseInsensitiveCompare:b.title];
        }
    }];
    for (SGLocalSong *song in songs) {
        SGRLRow *row = [SGRLRow new];
        row.kind = SGRLRowKindSong;
        row.title = song.title;
        row.detail = [NSString stringWithFormat:@"%@ · %@", song.artist, [self length:song.duration]];
        row.object = song;
        [rows addObject:row];
    }

    if (!rows.count) {
        SGRLRow *note = [SGRLRow new];
        note.kind = SGRLRowKindNote;
        note.title = _mode == SGRLModeFolder
            ? @"This folder is empty. Add songs from ⋯."
            : @"No songs yet. Add files with + or put them in On My iPhone › Spotify in the Files app.";
        [rows addObject:note];
    }

    _rows = rows;
    _playSongs = songs;
    [self showHeroText];
    [self.tableView reloadData];
}

- (NSString *)length:(double)seconds {
    if (seconds < 1) return @"--:--";
    NSInteger total = (NSInteger)lround(seconds);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

- (void)showHeroText {
    if (!self.hasHero) return;
    NSString *creator = nil, *line = nil;
    if (_mode == SGRLModeAlbum) {
        SGLocalAlbum *album = _object;
        creator = album.artist;
        line = [NSString stringWithFormat:@"%lu songs · %@", (unsigned long)album.songs.count, [self length:album.duration]];
    } else if (_mode == SGRLModeArtist) {
        SGLocalArtist *artist = _object;
        creator = @"Artist";
        line = [NSString stringWithFormat:@"%lu songs · %lu albums", (unsigned long)artist.songs.count, (unsigned long)artist.albums.count];
    } else if (_mode == SGRLModeFolder) {
        creator = @"On My iPhone › Spotify";
        line = [NSString stringWithFormat:@"%lu songs", (unsigned long)_playSongs.count];
    }
    [_hero showTitle:self.pageTitle creator:creator line:line];
    SGLocalSong *cover = [self folderCoverSong];
    UIImage *image = cover ? SGLocalCoverImage(cover, CGSizeMake(96, 96)) : nil;
    [_hero showPicture:image pageColor:nil];
    if ([_heroHost.hero isKindOfClass:SGRLikedArtistHero.class]) [(SGRLikedArtistHero *)_heroHost.hero showPicture];
    if (cover) _heroHost.pageColor = nil;
}

// The song whose artwork stands for the page: the album's cover, else the first song with one.
- (SGLocalSong *)folderCoverSong {
    NSArray<SGLocalSong *> *songs = _playSongs ?: @[];
    if (_mode == SGRLModeAlbum) songs = [(SGLocalAlbum *)_object songs];
    if (_mode == SGRLModeArtist) songs = [(SGLocalArtist *)_object songs];
    for (SGLocalSong *song in songs)
        if (song.hasCover || song.hasFolderCover) return song;
    return songs.firstObject;
}

- (void)takePageColor:(UIColor *)color {
    if (!color) return;
    _heroHost.pageColor = color;
    self.tableView.backgroundColor = [color colorWithAlphaComponent:0.08];
}

#pragma mark playback

- (void)playSongs:(NSArray<SGLocalSong *> *)songs {
    if (!songs.count) return;
    SGLocalSong *song = songs.firstObject;
    NSURL *uri = [NSURL URLWithString:song.URI];
    if (!SGOpenSpotifyURI(uri)) {
        SGLog(@"local files: Spotify would not open %@", uri);
    }
}

- (void)playAll { [self playSongs:_playSongs]; }

- (void)shuffleAll {
    NSMutableArray *songs = [_playSongs mutableCopy];
    for (NSUInteger i = songs.count; i > 1; i--) [songs exchangeObjectAtIndex:i - 1 withObjectAtIndex:arc4random_uniform((uint32_t)i)];
    [self playSongs:songs];
}

- (void)queueAll:(BOOL)queue {
    [self playSongs:_playSongs];
}

- (void)openAlbumArtist {
    if (_mode != SGRLModeAlbum) return;
    NSString *name = [(SGLocalAlbum *)_object artist];
    for (SGLocalArtist *artist in [SGLocalLibrary shared].artists) {
        if ([artist.name isEqualToString:name]) {
            [self push:[[SGRLPage alloc] initWithMode:SGRLModeArtist object:artist]];
            return;
        }
    }
}

- (void)push:(UIViewController *)page {
    SGShowPage(self, page);
}

#pragma mark editing

- (void)editSong:(SGLocalSong *)song {
    SGRLocalInfoEditor *editor = [[SGRLocalInfoEditor alloc] initWithURI:song.URI title:song.title];
    SGShowPage(self, editor);
}

- (void)findTagsForSong:(SGLocalSong *)song {
    __weak SGRLPage *weakSelf = self;
    SGLocalSuggestForSong(song, ^(NSArray<SGLocalMatch *> *matches, NSString *problem) {
        SGRLPage *page = weakSelf;
        if (!page) return;
        if (!matches.count) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"No Tags Found"
                                                                           message:problem ?: @"Nothing on Apple Music matched this song."
                                                                    preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            [page presentViewController:alert animated:YES completion:nil];
            return;
        }
        SGRLReview *review = [[SGRLReview alloc] initWithSong:song matches:matches];
        review.done = ^(BOOL replaced) { [page rebuild]; };
        SGShowPage(page, review);
    });
}

- (void)deleteSong:(SGLocalSong *)song {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Delete “%@”?", song.title]
                                                                   message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NSError *error = nil;
        if (![NSFileManager.defaultManager removeItemAtURL:song.file error:&error]) {
            SGLog(@"local files: %@", error);
            return;
        }
        [[SGLocalLibrary shared] renamed:song.file.path];
        [[SGLocalLibrary shared] reload:^{ [self rebuild]; }];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = self.view;
    alert.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:alert animated:YES completion:nil];
}

#pragma mark table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _rows.count; }

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SGRLRow *row = _rows[indexPath.row];
    if (row.kind == SGRLRowKindSong) {
        SGRLSongCell *cell = [tableView dequeueReusableCellWithIdentifier:@"song" forIndexPath:indexPath];
        SGLocalSong *song = row.object;
        [cell showSong:song numbered:NO];
        __weak SGRLPage *weakSelf = self;
        cell.moreTapped = ^{ [weakSelf showActionsForSong:song]; };
        [cell placeLineFrom:SGRSideMargin];
        return cell;
    }
    if (row.kind == SGRLRowKindFolder || row.kind == SGRLRowKindAlbum || row.kind == SGRLRowKindArtist) {
        SGRLNavCell *cell = [tableView dequeueReusableCellWithIdentifier:@"nav" forIndexPath:indexPath];
        NSString *symbol = row.kind == SGRLRowKindFolder ? @"folder" : row.kind == SGRLRowKindAlbum ? @"square.stack" : @"person";
        [cell showTitle:row.title symbol:symbol count:row.detail];
        [cell placeLineFrom:SGRSideMargin];
        return cell;
    }
    if (row.kind == SGRLRowKindNote) {
        SGRLNoteCell *cell = [tableView dequeueReusableCellWithIdentifier:@"note" forIndexPath:indexPath];
        [cell showText:row.title button:nil action:nil];
        [cell placeLineFrom:0];
        return cell;
    }
    SGRLCell *cell = [tableView dequeueReusableCellWithIdentifier:@"row" forIndexPath:indexPath];
    [cell showRow:row];
    [cell placeLineFrom:SGRSideMargin];
    return cell;
}

- (void)tagsChanged {
    [self rebuild];
}

- (void)showActionsForSong:(SGLocalSong *)song {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:song.title message:song.artist
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Play" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self playSongs:@[ song ]];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Edit Info" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [self editSong:song];
    }]];
    if (SGLocalFilesSuggestOn()) {
        [sheet addAction:[UIAlertAction actionWithTitle:@"Find Tags" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [self findTagsForSong:song];
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [self deleteSong:song];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    sheet.popoverPresentationController.sourceView = self.view;
    sheet.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    return _rows[indexPath.row].kind == SGRLRowKindNote ? 88 : kRowHeight;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    return section == 0 ? _header : nil;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return section == 0 ? 64 : 0;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    SGRLRow *row = _rows[indexPath.row];
    switch (row.kind) {
        case SGRLRowKindFolder:
            [self push:[[SGRLPage alloc] initWithMode:SGRLModeFolder object:row.object]];
            break;
        case SGRLRowKindAlbum:
            [self push:[[SGRLPage alloc] initWithMode:SGRLModeAlbum object:row.object]];
            break;
        case SGRLRowKindArtist:
            [self push:[[SGRLPage alloc] initWithMode:SGRLModeArtist object:row.object]];
            break;
        case SGRLRowKindSong:
            [self playSongs:@[ row.object ]];
            break;
        case SGRLRowKindAction:
            if (row.action) row.action();
            break;
        default:
            break;
    }
}

- (UIContextMenuConfiguration *)tableView:(UITableView *)tableView contextMenuConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath point:(CGPoint)point {
    SGRLRow *row = _rows[indexPath.row];
    if (row.kind != SGRLRowKindSong) return nil;
    SGLocalSong *song = row.object;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        UIAction *edit = [UIAction actionWithTitle:@"Edit Info" image:[UIImage systemImageNamed:@"pencil"] identifier:nil handler:^(UIAction *action) {
            [self editSong:song];
        }];
        UIAction *play = [UIAction actionWithTitle:@"Play" image:[UIImage systemImageNamed:@"play"] identifier:nil handler:^(UIAction *action) {
            [self playSongs:@[ song ]];
        }];
        UIAction *delete = [UIAction actionWithTitle:@"Delete" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction *action) {
            [self deleteSong:song];
        }];
        delete.attributes = UIMenuElementAttributesDestructive;
        return [UIMenu menuWithTitle:song.title children:@[ play, edit, delete ]];
    }];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    SGRLRow *row = _rows[indexPath.row];
    if (row.kind != SGRLRowKindSong) return nil;
    SGLocalSong *song = row.object;
    UIContextualAction *edit = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"Edit" handler:^(UIContextualAction *action, UIView *view, void (^completion)(BOOL)) {
        [self editSong:song];
        completion(YES);
    }];
    edit.backgroundColor = SGRSecondary();
    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Delete" handler:^(UIContextualAction *action, UIView *view, void (^completion)(BOOL)) {
        [self deleteSong:song];
        completion(YES);
    }];
    return [UISwipeActionsConfiguration configurationWithActions:@[ delete, edit ]];
}

#pragma mark search

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)searchText {
    _query = searchText;
    [self rebuild];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

#pragma mark scrolling

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (scrollView != self.tableView) return;
    [_heroHost followPull];
    if ([_heroHost.hero isKindOfClass:SGRLikedArtistHero.class]) [(SGRLikedArtistHero *)_heroHost.hero followPull];
}

#pragma mark the rest of Chroma's page

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [SGLocalDeferredReload start];
    [SGRLTagsWatcher start];
}

- (void)plusChanged { [self importFiles:NO]; }
- (void)libraryChanged { __weak SGRLPage *weakSelf = self; [[SGLocalLibrary shared] reload:^{ [weakSelf rebuild]; }]; }
- (NSString *)absolute:(NSString *)relative {
    return relative.length ? [SGLocalRootPath() stringByAppendingPathComponent:relative] : SGLocalRootPath();
}

- (void)renameFolder:(NSString *)path {
    NSString *name = path.lastPathComponent;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Rename Folder" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) { field.text = name; }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Rename" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *wanted = [alert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!wanted.length || [wanted isEqualToString:name]) return;
        NSString *parent = path.stringByDeletingLastPathComponent;
        NSString *target = parent.length ? [parent stringByAppendingPathComponent:wanted] : wanted;
        NSError *error = nil;
        if (![NSFileManager.defaultManager moveItemAtPath:[self absolute:path] toPath:[self absolute:target] error:&error]) {
            SGLog(@"local files: %@", error);
            return;
        }
        [[SGLocalLibrary shared] renamed:[self absolute:target]];
        [self.navigationController popViewControllerAnimated:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)deleteFolder:(NSString *)path pop:(BOOL)pop {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Delete “%@”?", path.lastPathComponent]
                                                                   message:@"Its songs are deleted from On My iPhone › Spotify."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    [alert addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        NSError *error = nil;
        if (![NSFileManager.defaultManager removeItemAtPath:[self absolute:path] error:&error]) {
            SGLog(@"local files: %@", error);
            return;
        }
        [[SGLocalLibrary shared] renamed:[self absolute:path]];
        if (pop) [self.navigationController popViewControllerAnimated:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    alert.popoverPresentationController.sourceView = self.view;
    alert.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width / 2, self.view.bounds.size.height / 2, 1, 1);
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)addSongs:(NSArray *)songs to:(id)object numbered:(BOOL)numbered { (void)songs; (void)object; (void)numbered; }
- (void)addAlbumGrid:(NSArray *)albums to:(NSMutableArray *)rows { (void)albums; (void)rows; }
- (NSUInteger)columns { return 2; }
- (void)addPlayButtonsTo:(UIView *)view { (void)view; }
- (NSArray *)untaggedSongs { return _untagged ?: @[]; }
- (NSString *)albumLineFor:(SGLocalAlbum *)album { return [NSString stringWithFormat:@"%@ · %lu", album.artist, (unsigned long)album.songs.count]; }
- (void)lookUp { }
- (void)lookUpNext { }
- (void)reloadRowFor:(id)object { (void)object; [self.tableView reloadData]; }
- (void)reviewSong:(SGLocalSong *)song { [self editSong:song]; }
- (void)dropSongs:(NSArray *)songs { (void)songs; }
- (void)replaceAll { [self rebuild]; }
- (void)configureSuggest:(UITableViewCell *)cell song:(SGLocalSong *)song { (void)cell; (void)song; }
@end

#pragma mark - SGRLocalInfoEditor

typedef NS_ENUM(NSInteger, SGRLField) {
    SGRLFieldTitle = 0, SGRLFieldArtist, SGRLFieldAlbum, SGRLFieldAlbumArtist, SGRLFieldGenre,
    SGRLFieldYear, SGRLFieldTrack, SGRLFieldTrackCount, SGRLFieldDisc,
};

@implementation SGRLocalInfoEditor {
    NSString *_uri;
    NSString *_heading;
    NSString *_problem;
    NSURL *_file;
    SGLocalTags *_tags;
    SGLocalSong *_song;
    NSArray *_shown;
    NSMutableArray<UITextField *> *_fields;
    UITextField *_trackCount;
    NSInteger _coverChange;
    NSData *_newCover;
    BOOL _hasCover;
    BOOL _saving;
    BOOL _loaded;
    UIImageView *_cover;
}

- (instancetype)initWithURI:(NSString *)URI title:(NSString *)title {
    self = [super initWithStyle:UITableViewStyleInsetGrouped];
    if (!self) return nil;
    _uri = URI;
    _heading = title;
    self.title = @"Edit Info";
    return self;
}

- (UITextField *)fieldWithPlaceholder:(NSString *)placeholder {
    UITextField *field = [[UITextField alloc] initWithFrame:CGRectMake(0, 0, 180, 36)];
    field.placeholder = placeholder;
    field.textAlignment = NSTextAlignmentRight;
    field.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    field.textColor = UIColor.labelColor;
    field.returnKeyType = UIReturnKeyDone;
    field.delegate = (id<UITextFieldDelegate>)self;
    field.tag = _fields.count;
    [_fields addObject:field];
    return field;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.tableView.backgroundColor = SGPageBackground();
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemSave target:self action:@selector(save)];
    _fields = [NSMutableArray array];
    [self resolveTitle];
    [self findFile];
}

- (void)resolveTitle {
    if (!_uri.length) return;
    _song = [[SGLocalLibrary shared] songForURI:_uri];
    _heading = _song.title ?: _heading;
}

- (void)findFile {
    if (!_song.file) {
        [self failWith:@"The file for this track wasn't found in On My iPhone › Spotify."];
        return;
    }
    _file = _song.file;
    _tags = [SGLocalTags tagsForFile:_file];
    _hasCover = _tags.hasCover;
    [self showTags:_tags];
}

- (void)failWith:(NSString *)problem {
    _problem = problem;
    [self.tableView reloadData];
}

- (void)showTags:(SGLocalTags *)tags {
    _loaded = YES;
    if (!_fields.count) {
        static NSString *placeholders[] = { @"Title", @"Artist", @"Album", @"Album artist", @"Genre",
                                            @"Year", @"Track", @"Count", @"Disc" };
        for (NSInteger i = 0; i < 9; i++) {
            UITextField *field = [self fieldWithPlaceholder:placeholders[i]];
            field.text = [self tagValue:(SGRLField)i];
            field.tag = i;
        }
    }
    [self.tableView reloadData];
}

- (BOOL)editable { return _tags.writable; }

- (BOOL)changed {
    if (_coverChange) return YES;
    if (!_loaded) return NO;
    return ![_tags.title isEqual:[self valueAt:SGRLFieldTitle]] ||
           ![_tags.artist isEqual:[self valueAt:SGRLFieldArtist]] ||
           ![_tags.album isEqual:[self valueAt:SGRLFieldAlbum]];
}

- (NSString *)valueAt:(SGRLField)field {
    if ((NSUInteger)field >= _fields.count) return nil;
    NSString *text = _fields[field].text;
    return text.length ? text : nil;
}

- (void)refresh {
    [self.tableView reloadData];
}

#pragma mark table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return _loaded ? 3 : 1; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (!_loaded) return 1;
    if (section == 0) return 9;
    if (section == 1) return _hasCover || _newCover.length ? 2 : 1;
    return 4;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    if (!_loaded) return nil;
    return section == 0 ? @"Tags" : section == 1 ? @"Artwork" : @"File";
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 2) return _tags.readOnlyReason ?: @"The file is rewritten in place when you save.";
    return nil;
}

- (UITableViewCell *)plainCell:(NSString *)identifier {
    UITableViewCell *cell = [self.tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleValue1 reuseIdentifier:identifier];
    return cell;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (!_loaded) {
        UITableViewCell *cell = [self plainCell:@"note"];
        cell.textLabel.text = _problem ?: @"Looking for Tags…";
        cell.textLabel.numberOfLines = 0;
        cell.textLabel.textColor = UIColor.secondaryLabelColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        return cell;
    }
    if (indexPath.section == 0) {
        static NSString *names[] = { @"Title", @"Artist", @"Album", @"Album Artist", @"Genre",
                                     @"Year", @"Track", @"Track Count", @"Disc" };
        static NSString *placeholders[] = { @"Title", @"Artist", @"Album", @"Album artist", @"Genre",
                                            @"Year", @"Track", @"Count", @"Disc" };
        UITableViewCell *cell = [self plainCell:@"field"];
        cell.textLabel.text = names[indexPath.row];
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        (void)placeholders;
        if ((NSUInteger)indexPath.row < _fields.count) cell.accessoryView = _fields[indexPath.row];
        return cell;
    }
    if (indexPath.section == 1) {
        UITableViewCell *cell = [self plainCell:@"cover"];
        if (indexPath.row == 0) {
            cell.textLabel.text = _hasCover || _newCover.length ? @"Cover" : @"No cover";
            cell.imageView.image = [self coverImage];
            cell.imageView.frame = CGRectMake(0, 0, 44, 44);
            cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
        } else {
            cell.textLabel.text = @"Remove Cover";
            cell.textLabel.textColor = UIColor.systemRedColor;
            cell.imageView.image = nil;
        }
        return cell;
    }
    UITableViewCell *cell = [self plainCell:@"fact"];
    NSArray *facts = [self fileFacts];
    cell.textLabel.text = facts[indexPath.row * 2];
    cell.detailTextLabel.text = facts[indexPath.row * 2 + 1];
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
    return cell;
}

- (NSString *)tagValue:(SGRLField)field {
    switch (field) {
        case SGRLFieldTitle: return _tags.title;
        case SGRLFieldArtist: return _tags.artist;
        case SGRLFieldAlbum: return _tags.album;
        case SGRLFieldAlbumArtist: return _tags.albumArtist;
        case SGRLFieldGenre: return _tags.genre;
        case SGRLFieldYear: return _tags.year ? @(_tags.year).stringValue : nil;
        case SGRLFieldTrack: return _tags.trackNumber ? @(_tags.trackNumber).stringValue : nil;
        case SGRLFieldTrackCount: return _tags.trackCount ? @(_tags.trackCount).stringValue : nil;
        case SGRLFieldDisc: return _tags.discNumber ? @(_tags.discNumber).stringValue : nil;
    }
    return nil;
}

- (UIImage *)coverImage {
    if (_newCover.length) return [UIImage imageWithData:_newCover];
    if (!_file) return nil;
    return SGLocalCoverImage(_song, CGSizeMake(44, 44));
}

- (NSArray *)fileFacts {
    if (!_file) return @[ @"File", _uri ?: @"" ];
    NSDictionary *values = [_file resourceValuesForKeys:@[ NSURLFileSizeKey ] error:NULL];
    unsigned long long size = [values[NSURLFileSizeKey] unsignedLongLongValue];
    return @[ @"Format", _tags.format ?: @"-",
              @"Length", _tags.duration > 0 ? [NSString stringWithFormat:@"%ld:%02ld", (long)((NSInteger)_tags.duration / 60), (long)((NSInteger)_tags.duration % 60)] : @"--:--",
              @"Size", [NSByteCountFormatter stringFromByteCount:(long long)size countStyle:NSByteCountFormatterCountStyleFile],
              @"File", _file.lastPathComponent ?: @"-" ];
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 1) return;
    if (indexPath.row == 0) [self choosePhoto];
    else [self removeCover];
}

- (void)fieldChanged {
    [self.tableView reloadData];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

#pragma mark cover

- (void)choosePhoto {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[ UTTypeImage ] asCopy:YES];
    picker.delegate = (id<UIDocumentPickerDelegate>)self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSData *data = [NSData dataWithContentsOfURL:url];
    if (scoped) [url stopAccessingSecurityScopedResource];
    if (!data.length) { [self takeCover:nil]; return; }
    [self takeCover:data];
}

- (void)takeCover:(NSData *)cover {
    _newCover = cover ?: [NSData data];
    _coverChange = 1;
    _hasCover = _newCover.length > 0;
    [self.tableView reloadData];
}

- (void)removeCover {
    _newCover = [NSData data];
    _coverChange = 1;
    _hasCover = NO;
    [self.tableView reloadData];
}

#pragma mark save

- (void)cancel {
    if ([self changed]) { [self confirmDiscard:nil]; return; }
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)confirmDiscard:(id)sender {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Discard changes?" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Discard" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [self.navigationController popViewControllerAnimated:YES];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Keep Editing" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)save {
    if (_saving || !_loaded) return;
    _saving = YES;
    SGLocalTags *tags = [SGLocalTags tagsForFile:_file];
    tags.title = [self valueAt:SGRLFieldTitle];
    tags.artist = [self valueAt:SGRLFieldArtist];
    tags.album = [self valueAt:SGRLFieldAlbum];
    tags.albumArtist = [self valueAt:SGRLFieldAlbumArtist];
    tags.genre = [self valueAt:SGRLFieldGenre];
    tags.year = [[self valueAt:SGRLFieldYear] integerValue];
    tags.trackNumber = [[self valueAt:SGRLFieldTrack] integerValue];
    tags.trackCount = [[self valueAt:SGRLFieldTrackCount] integerValue];
    tags.discNumber = [[self valueAt:SGRLFieldDisc] integerValue];
    SGLocalSaveItem *item = [SGLocalInfoEditor saveTags:tags cover:_newCover forSong:_song];
    _saving = NO;
    if (item.error) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Couldn't Save" message:item.error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [self presentViewController:alert animated:YES completion:nil];
        return;
    }
    SGLocalClearThumbs();
    [self.navigationController popViewControllerAnimated:YES];
}

@end

#pragma mark - entry points

UIViewController *SGRLLocalFilesPage(void) {
    return [[SGRLPage alloc] initWithMode:SGRLModeLibrary object:nil];
}

UIViewController *SGRLLocalFilesSettingsPage(void) {
    return SGLocalFilesSettingsPage();
}

void SGRLLocalFilesImport(UIViewController *host, NSString *destination) {
    static char key;
    SGRLImporter *importer = [SGRLImporter new];
    importer.destination = destination ?: @"";
    importer.host = host;
    objc_setAssociatedObject(host, &key, importer, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [importer chooseFiles:YES from:host];
}
