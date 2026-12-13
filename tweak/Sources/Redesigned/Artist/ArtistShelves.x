// Artist redesign: the artist's releases as rows of large covers under a heading, the Music app's
// discography, in place of Spotify's horizontal carousel.
//
// The release cards are CreatorPageImpl's own: element-Album_Release- (and the downloaded ones,
// element-Album_Downloaded_Release-), read from Spotify 9.2.8's strings, so the carousel is the
// collection view over them in any language. What a card says is read generically -- the largest
// picture is the cover, the label with the largest font is the title, a four-digit label is the year --
// and the rows are the years, newest first, since the release's type (album, single, EP) is not on the
// card; the section's chips (element-Popular_Releases_Chips-id) are what Chroma groups by. A carousel
// that reads fewer than two titled cards is left alone, and the switch is off by default, so a wrong
// guess shows nothing rather than the wrong thing. Tapping a cover fires the card it was read from,
// so the release opens wherever Spotify's own card opened.
//
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Artist.h"

static const CGFloat kSide = 16, kHeading = 26, kCardWidth = 132, kCover = 132, kCardHeight = 168, kShelfGap = 14;

#pragma mark - the release

@interface SGRArtistRelease : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *title;
@property (nonatomic) NSInteger year;
@property (nonatomic) NSInteger day;
@property (nonatomic, strong) NSURL *coverURL;
// Not Chroma's: the card the release was read from, so a tap goes where Spotify's went, and the
// cover it is already showing.
@property (nonatomic, weak) UIView *source;
@property (nonatomic, strong) UIImage *cover;
@end

@implementation SGRArtistRelease
@end

#pragma mark - the card

@interface SGRArtistShelfCard : UICollectionViewCell
@property (nonatomic, strong) UIImageView *cover;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *year;
@property (nonatomic, strong) NSURL *coverURL;
@property (nonatomic, copy) NSString *uri;
- (void)showRelease:(SGRArtistRelease *)release artist:(NSString *)artist;
@end

@implementation SGRArtistShelfCard

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = SGRRadiusCover;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _cover.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.08];
    [self.contentView addSubview:_cover];

    _title = [UILabel new];
    _title.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    _title.textColor = SGRPrimary();
    [self.contentView addSubview:_title];

    _year = [UILabel new];
    _year.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryLarge);
    _year.textColor = SGRSecondary();
    [self.contentView addSubview:_year];
    return self;
}

- (void)showRelease:(SGRArtistRelease *)release artist:(NSString *)artist {
    self.uri = release.uri;
    self.coverURL = release.coverURL;
    _cover.image = release.cover;
    _title.text = release.title;
    _year.text = release.year ? @(release.year).stringValue : artist;
}

- (void)prepareForReuse {
    [super prepareForReuse];
    _cover.image = nil;
    _title.text = nil;
    _year.text = nil;
    self.coverURL = nil;
    self.uri = nil;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6 : 1;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _cover.frame = CGRectMake(0, 0, bounds.size.width, kCover);
    _title.frame = CGRectMake(0, kCover + 6, bounds.size.width, 18);
    _year.frame = CGRectMake(0, kCover + 24, bounds.size.width, 14);
}

@end

#pragma mark - the shelf

@interface SGRArtistShelf : UIView <UICollectionViewDataSource, UICollectionViewDelegate>
@property (nonatomic, strong) UIButton *heading;
@property (nonatomic, strong) UILabel *headingLabel;
@property (nonatomic, strong) UIImageView *chevron;
@property (nonatomic, strong) UICollectionView *row;
@property (nonatomic, strong) NSArray<SGRArtistRelease *> *releases;
@property (nonatomic, copy) NSString *chip;
@property (nonatomic, copy) void (^open)(SGRArtistRelease *release);
@property (nonatomic, copy) void (^openAll)(NSString *chip);
- (instancetype)initWithTitle:(NSString *)title chip:(NSString *)chip releases:(NSArray<SGRArtistRelease *> *)releases;
@end

@implementation SGRArtistShelf

- (instancetype)initWithTitle:(NSString *)title chip:(NSString *)chip releases:(NSArray<SGRArtistRelease *> *)releases {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _chip = [chip copy];
    _releases = releases;

    _headingLabel = [UILabel new];
    _headingLabel.text = title;
    _headingLabel.font = SGRFont(UIFontTextStyleTitle3, UIFontWeightBold, UIContentSizeCategoryExtraLarge);
    _headingLabel.textColor = SGRPrimary();
    [self addSubview:_headingLabel];

    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = SGRTertiary();
    [self addSubview:_chevron];

    _heading = [UIButton buttonWithType:UIButtonTypeCustom];
    [_heading addTarget:self action:@selector(headingTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_heading];

    UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
    layout.scrollDirection = UICollectionViewScrollDirectionHorizontal;
    layout.itemSize = CGSizeMake(kCardWidth, kCardHeight);
    layout.minimumLineSpacing = 10;
    layout.sectionInset = UIEdgeInsetsMake(0, kSide, 0, kSide);
    _row = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _row.backgroundColor = UIColor.clearColor;
    _row.showsHorizontalScrollIndicator = NO;
    _row.dataSource = self;
    _row.delegate = self;
    [_row registerClass:SGRArtistShelfCard.class forCellWithReuseIdentifier:@"card"];
    [self addSubview:_row];
    return self;
}

- (void)headingTapped {
    if (self.openAll) self.openAll(self.chip);
}

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return (NSInteger)self.releases.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)path {
    SGRArtistShelfCard *card = [collectionView dequeueReusableCellWithReuseIdentifier:@"card" forIndexPath:path];
    [card showRelease:self.releases[(NSUInteger)path.item] artist:nil];
    return card;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)path {
    [collectionView deselectItemAtIndexPath:path animated:NO];
    if (self.open) self.open(self.releases[(NSUInteger)path.item]);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _headingLabel.frame = CGRectMake(kSide, 0, bounds.size.width - kSide * 2 - 18, kHeading);
    _chevron.frame = CGRectMake(bounds.size.width - kSide - 8, (kHeading - 12) / 2, 8, 12);
    _heading.frame = CGRectMake(0, 0, bounds.size.width, kHeading);
    _row.frame = CGRectMake(0, kHeading, bounds.size.width, kCardHeight);
}

@end

#pragma mark - the shelves

@interface SGRArtistShelvesView : UIView
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) void (^changed)(void);
@property (nonatomic, readonly) BOOL ready;
@property (nonatomic, copy) void (^openRelease)(SGRArtistRelease *release);
- (instancetype)initWithArtist:(NSString *)artist changed:(void (^)(void))changed;
- (BOOL)build:(NSDictionary<NSString *, NSArray<SGRArtistRelease *> *> *)sections;
- (CGFloat)heightForWidth:(CGFloat)width;
@end

@implementation SGRArtistShelvesView {
    NSArray<SGRArtistShelf *> *_shelves;
}

- (instancetype)initWithArtist:(NSString *)artist changed:(void (^)(void))changed {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _artist = [artist copy];
    _changed = [changed copy];
    return self;
}

- (BOOL)ready {
    return _shelves.count > 0;
}

// Newest year first, and whatever has no year last under "Releases".
- (BOOL)build:(NSDictionary<NSString *, NSArray<SGRArtistRelease *> *> *)sections {
    for (SGRArtistShelf *shelf in _shelves) [shelf removeFromSuperview];
    NSMutableArray<SGRArtistShelf *> *shelves = [NSMutableArray array];
    NSArray<NSString *> *chips = [sections.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        BOOL aYear = a.integerValue > 0, bYear = b.integerValue > 0;
        if (aYear != bYear) return aYear ? NSOrderedAscending : NSOrderedDescending;
        return [b compare:a options:NSNumericSearch];
    }];
    __weak SGRArtistShelvesView *weakSelf = self;
    for (NSString *chip in chips) {
        NSArray<SGRArtistRelease *> *releases = sections[chip];
        if (!releases.count) continue;
        NSString *title = chip.integerValue > 0 ? chip : @"Releases";
        SGRArtistShelf *shelf = [[SGRArtistShelf alloc] initWithTitle:title chip:chip releases:releases];
        shelf.open = ^(SGRArtistRelease *release) {
            if (weakSelf.openRelease) weakSelf.openRelease(release);
        };
        [self addSubview:shelf];
        [shelves addObject:shelf];
    }
    _shelves = shelves;
    if (self.changed) self.changed();
    return shelves.count > 0;
}

- (CGFloat)heightForWidth:(CGFloat)width {
    return _shelves.count * (kHeading + kCardHeight + kShelfGap);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat y = 0;
    for (SGRArtistShelf *shelf in _shelves) {
        shelf.frame = CGRectMake(0, y, CGRectGetWidth(self.bounds), kHeading + kCardHeight);
        y = CGRectGetMaxY(shelf.frame) + kShelfGap;
    }
}

@end

#pragma mark - the page

static char kShelvesKey, kReleaseKey, kDownloadedKey, kCarouselKey, kTitleKey;

// Whether the view is, or holds, one of CreatorPageImpl's release cards.
static BOOL holdsRelease(UIView *view) {
    NSString *identifier = view.accessibilityIdentifier;
    if ([identifier hasPrefix:@"element-Album_Release-"] || [identifier hasPrefix:@"element-Album_Downloaded_Release-"]) return YES;
    for (UIView *sub in view.subviews) {
        if (holdsRelease(sub)) return YES;
    }
    return NO;
}

static NSInteger yearIn(NSString *text) {
    NSMutableString *digits = [NSMutableString string];
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if ([[NSCharacterSet decimalDigitCharacterSet] characterIsMember:c]) {
            [digits appendFormat:@"%C", c];
            if (digits.length == 4) break;
        } else {
            [digits setString:@""];
        }
    }
    NSInteger year = digits.integerValue;
    return year >= 1900 && year <= 2100 ? year : 0;
}

// The cards of the carousel, each read as one release: its largest picture, its largest label as the
// title, its first four-digit label as the year.
static NSDictionary<NSString *, NSArray<SGRArtistRelease *> *> *sectionsIn(UICollectionView *carousel) {
    NSMutableDictionary<NSString *, NSMutableArray<SGRArtistRelease *> *> *sections = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *titles = [NSMutableSet set];
    for (UIView *view in carousel.subviews) {
        if (![view isKindOfClass:UICollectionViewCell.class] || !holdsRelease(view)) continue;
        __block UIImage *cover = nil;
        __block CGFloat coverArea = 0;
        NSMutableArray<UILabel *> *labels = [NSMutableArray array];
        SGForEachView(view, ^(UIView *v) {
            if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image) {
                CGRect frame = [v convertRect:v.bounds toView:carousel];
                CGFloat area = CGRectGetWidth(frame) * CGRectGetHeight(frame);
                if (area >= coverArea) { coverArea = area; cover = ((UIImageView *)v).image; }
            } else if ([v isKindOfClass:UILabel.class] && ((UILabel *)v).text.length) {
                [labels addObject:(UILabel *)v];
            }
        });
        [labels sortUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
            return a.font.pointSize > b.font.pointSize ? NSOrderedAscending : NSOrderedDescending;
        }];
        NSString *title = labels.count ? labels.firstObject.text : nil;
        if (!title.length || [titles containsObject:title]) continue;
        [titles addObject:title];

        SGRArtistRelease *release = [SGRArtistRelease new];
        release.title = title;
        release.cover = cover;
        release.source = view;
        for (UILabel *label in labels) {
            if ((release.year = yearIn(label.text))) break;
        }
        NSString *chip = release.year ? @(release.year).stringValue : @"Releases";
        NSMutableArray<SGRArtistRelease *> *list = sections[chip];
        if (!list) { list = [NSMutableArray array]; sections[chip] = list; }
        [list addObject:release];
    }
    NSInteger count = 0;
    for (NSArray *list in sections.allValues) count += (NSInteger)list.count;
    return count >= 2 ? sections : nil;
}

static UICollectionView *carouselIn(UIView *cell) {
    UIView *card = SGRFindByIdentifier(cell, @"element-Album_Release-*", &kReleaseKey)
        ?: SGRFindByIdentifier(cell, @"element-Album_Downloaded_Release-*", &kDownloadedKey);
    for (UIView *view = card; view; view = view.superview) {
        if ([view isKindOfClass:UICollectionView.class]) return (UICollectionView *)view;
    }
    return nil;
}

// The artist's name, where the header draws it, for a release with no year to show under its title.
static NSString *artistIn(UIView *page) {
    UIView *title = SGRFindByIdentifier(page, @"Encore.AdaptiveTitle", &kTitleKey);
    __block NSString *name = nil;
    if (title) {
        SGForEachView(title, ^(UIView *v) {
            if (!name && [v isKindOfClass:UILabel.class]) name = ((UILabel *)v).text;
        });
    }
    return name ?: @"";
}

%hook _TtC12Element_List18CollectionViewCell
- (UICollectionViewLayoutAttributes *)preferredLayoutAttributesFittingAttributes:(UICollectionViewLayoutAttributes *)attributes {
    UICollectionViewLayoutAttributes *result = %orig;
    UICollectionViewCell *cell = (UICollectionViewCell *)self;
    SGRArtistShelvesView *shelves = objc_getAssociatedObject(cell, &kShelvesKey);
    UIView *page = SGRArtistPageOf(cell);
    UICollectionView *carousel = page ? carouselIn(cell) : nil;
    if (!carousel || !attributes.indexPath) {
        // Another section on the same cell: the shelves go and Spotify's carousel comes back.
        if (shelves) shelves.hidden = YES;
        UIView *last = objc_getAssociatedObject(cell, &kCarouselKey);
        objc_setAssociatedObject(cell, &kCarouselKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (last && last.alpha == 0) last.alpha = 1;
        return result;
    }
    if (!SGFlag(SGRKeyArtistReleaseShelves, NO)) return result;

    NSDictionary *sections = sectionsIn(carousel);
    if (!sections) return result;
    objc_setAssociatedObject(cell, &kCarouselKey, carousel, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (!shelves) {
        shelves = [[SGRArtistShelvesView alloc] initWithArtist:@"" changed:nil];
        shelves.openRelease = ^(SGRArtistRelease *release) {
            if (release.source) SGRActivate(release.source);
        };
        [cell.contentView addSubview:shelves];
        objc_setAssociatedObject(cell, &kShelvesKey, shelves, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    shelves.artist = artistIn(page);
    if (![shelves build:sections]) return result;
    shelves.hidden = NO;
    CGRect frame = [carousel convertRect:carousel.bounds toView:cell.contentView];
    CGFloat height = [shelves heightForWidth:CGRectGetWidth(frame)];
    shelves.frame = CGRectMake(0, CGRectGetMinY(frame), CGRectGetWidth(frame), height);
    carousel.alpha = 0;
    CGSize size = result.size;
    size.height = height;
    result.size = size;
    return result;
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC12Element_List18CollectionViewCell"]);
}
