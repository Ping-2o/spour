// The Top picks hero, rebuilt from the member dump. Every number the dump cannot give (sizes, insets,
// alphas, the stand-in wait) is in kHeroDefaults below, marked inferred, rather than scattered through
// the code: on a device the table is the one place to tune.
//
// What the dump does say is the shape: the hero is a UIView with a flow layout and a collection of
// picks (`_flow`, `_picks`, `_count`, `_centered`), maps colours and mirrors per cover (`_colors`,
// `_mirrors`), keeps a snapshot of the last shelf (`_snapshot`), paints the field behind (`_fieldPainted`),
// and reads a shelf (`showShelf:named:`, `read:at:`, `fill:at:layout:`). The cell is a cover, its mirror,
// a shade, glass and two labels (`_cover`, `_mirror`, `_shade`, `_glass`, `_words`, `_title`, `_subtitle`).
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "HomeKeys.h"
#import "HomeReader.h"
#import "HomeHero.h"

#pragma mark - defaults

// Inferred constants: the member dump has selectors, not geometry. Tuned for a 402pt-wide iPhone; the
// card keeps its aspect at any width.
typedef struct {
    CGFloat cardWidth;     // one card's width as a fraction of the hero's
    CGFloat cardAspect;    // card height over card width
    CGFloat sideInset;     // leading and trailing inset of the carousel
    CGFloat topInset;
    CGFloat bottomInset;
    CGFloat wordsInset;    // the words' inset inside a card
    CGFloat shadeFrom;     // where the shade starts, as a fraction of the card's height
    CGFloat shadeAlpha;    // the shade's darkest alpha
    CGFloat fieldAlpha;    // the cover colour painted behind the hero
    CGFloat standInCount;  // placeholders shown before the shelf has cards
    NSTimeInterval standInWait;
} SGRHeroDefaults;

static const SGRHeroDefaults kHeroDefaults = {
    .cardWidth = 0.78,
    .cardAspect = 1.24,
    .sideInset = 16,
    .topInset = 8,
    .bottomInset = 12,
    .wordsInset = 16,
    .shadeFrom = 0.42,
    .shadeAlpha = 0.92,
    .fieldAlpha = 0.55,
    .standInCount = 3,
    .standInWait = 1.5,
};

#pragma mark - helpers

static BOOL shown(UIView *view, UIView *root) {
    for (UIView *v = view; v && v != root; v = v.superview) {
        if (v.hidden || v.alpha == 0) return NO;
    }
    return YES;
}

static UIImageView *coverIn(UIView *card) {
    __block UIImageView *cover = nil;
    SGForEachView(card, ^(UIView *v) {
        if (![v isKindOfClass:UIImageView.class] || !shown(v, card)) return;
        UIImageView *image = (UIImageView *)v;
        if (!cover || image.bounds.size.width * image.bounds.size.height > cover.bounds.size.width * cover.bounds.size.height) cover = image;
    });
    return cover;
}

static UILabel *titleIn(UIView *card) {
    __block UILabel *title = nil;
    SGForEachView(card, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class] || !shown(v, card)) return;
        UILabel *label = (UILabel *)v;
        if (!label.text.length) return;
        if (!title || label.font.pointSize > title.font.pointSize) title = label;
    });
    return title;
}

static UILabel *artistIn(UIView *card) {
    __block UILabel *artist = nil;
    SGForEachView(card, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class] || !shown(v, card)) return;
        UILabel *label = (UILabel *)v;
        if (!label.text.length) return;
        if (!artist || label.font.pointSize < artist.font.pointSize) artist = label;
    });
    return artist;
}

static UIImage *mirrored(UIImage *image) {
    if (!image) return nil;
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = image.scale;
    format.opaque = NO;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:image.size format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef cg = context.CGContext;
        CGContextTranslateCTM(cg, image.size.width, 0);
        CGContextScaleCTM(cg, -1, 1);
        [image drawInRect:CGRectMake(0, 0, image.size.width, image.size.height)];
    }];
}

#pragma mark - pick

@implementation SGRHomePick

- (BOOL)isEqual:(id)object {
    if (self == object) return YES;
    if (![object isKindOfClass:SGRHomePick.class]) return NO;
    SGRHomePick *other = object;
    return [self.label isEqualToString:other.label] && [self.title isEqualToString:other.title] && [self.artist isEqualToString:other.artist];
}

- (NSUInteger)hash {
    return self.label.hash ^ self.title.hash;
}

@end

@implementation SGRHomeStandIn
@end

#pragma mark - shade

@implementation SGRHomePickShade

+ (Class)layerClass {
    return CAGradientLayer.class;
}

@end

#pragma mark - cell

static char kWordsGlassKey;

@interface SGRHomePickCell ()
@property (nonatomic, strong) SGRHomePickShade *shade;
@property (nonatomic, strong) UIView *glassHost;
@property (nonatomic, strong) UIView *words;
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UIImageView *mirrorView;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *subtitleLabel;
@property (nonatomic, strong) UIColor *plateColor;
@property (nonatomic) BOOL tinted;
@end

@implementation SGRHomePickCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.contentView.clipsToBounds = YES;
    self.contentView.layer.cornerRadius = SGRRadiusCard;
    self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    self.contentView.backgroundColor = SGRNeutralField();

    _coverView = [UIImageView new];
    _coverView.contentMode = UIViewContentModeScaleAspectFill;
    _coverView.clipsToBounds = YES;
    [self.contentView addSubview:_coverView];

    _mirrorView = [UIImageView new];
    _mirrorView.contentMode = UIViewContentModeScaleAspectFill;
    _mirrorView.clipsToBounds = YES;
    _mirrorView.alpha = 0;
    [self.contentView addSubview:_mirrorView];

    _shade = [SGRHomePickShade new];
    _shade.userInteractionEnabled = NO;
    [self.contentView addSubview:_shade];

    _glassHost = [UIView new];
    _glassHost.userInteractionEnabled = NO;
    _glassHost.accessibilityElementsHidden = YES;
    [self.contentView addSubview:_glassHost];

    _words = [UIView new];
    _words.userInteractionEnabled = NO;
    [self.contentView addSubview:_words];

    _titleLabel = [UILabel new];
    _titleLabel.textColor = SGRPrimary();
    _titleLabel.font = SGRFont(UIFontTextStyleHeadline, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    _titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_words addSubview:_titleLabel];

    _subtitleLabel = [UILabel new];
    _subtitleLabel.textColor = SGRSecondary();
    _subtitleLabel.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryLarge);
    _subtitleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [_words addSubview:_subtitleLabel];

    CAGradientLayer *gradient = (CAGradientLayer *)_shade.layer;
    gradient.colors = @[(id)UIColor.clearColor.CGColor, (id)[UIColor.blackColor colorWithAlphaComponent:kHeroDefaults.shadeAlpha].CGColor];
    gradient.locations = @[@0, @1];
    return self;
}

- (UIImageView *)cover { return _coverView; }
- (UIImageView *)mirror { return _mirrorView; }
- (UILabel *)title { return _titleLabel; }
- (UILabel *)subtitle { return _subtitleLabel; }
- (UIColor *)plate { return _plateColor; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    if (!CGRectEqualToRect(_coverView.frame, bounds)) _coverView.frame = bounds;
    if (!CGRectEqualToRect(_mirrorView.frame, bounds)) _mirrorView.frame = bounds;

    CGFloat shadeHeight = bounds.size.height * (1 - kHeroDefaults.shadeFrom);
    CGRect shade = CGRectMake(0, bounds.size.height - shadeHeight, bounds.size.width, shadeHeight);
    if (!CGRectEqualToRect(_shade.frame, shade)) _shade.frame = shade;

    CGFloat wordsHeight = ceil(_titleLabel.font.lineHeight + _subtitleLabel.font.lineHeight + 4);
    CGRect words = CGRectMake(kHeroDefaults.wordsInset, bounds.size.height - wordsHeight - kHeroDefaults.wordsInset,
                              bounds.size.width - kHeroDefaults.wordsInset * 2, wordsHeight);
    if (!CGRectEqualToRect(_words.frame, words)) _words.frame = words;
    CGRect glass = CGRectInset(words, -kHeroDefaults.wordsInset, -kHeroDefaults.wordsInset / 2);
    if (!CGRectEqualToRect(_glassHost.frame, glass)) _glassHost.frame = glass;
    SGRGlassRoundedInside(_glassHost, &kWordsGlassKey, _glassHost.bounds.size, SGRRadiusCard);
    CGFloat titleHeight = ceil(_titleLabel.font.lineHeight);
    _titleLabel.frame = CGRectMake(0, 0, words.size.width, titleHeight);
    _subtitleLabel.frame = CGRectMake(0, titleHeight + 2, words.size.width, words.size.height - titleHeight - 2);
}

- (void)setPlate:(UIColor *)plate tinted:(BOOL)tinted animated:(BOOL)animated {
    _tinted = tinted;
    _plateColor = plate;
    UIColor *fill = plate ?: SGRNeutralField();
    if (tinted && plate) fill = [plate colorWithAlphaComponent:0.35];
    void (^apply)(void) = ^{
        self.contentView.backgroundColor = fill;
    };
    if (animated) SGRAnimate(SGRMotionFade, apply, nil);
    else apply();
}

- (void)setMirrorImage:(UIImage *)image animated:(BOOL)animated {
    if (!SGFlag(SGRHomeMirror, NO)) image = nil;
    if (_mirrorView.image == image) return;
    _mirrorView.image = image;
    CGFloat alpha = image ? 1 : 0;
    if (animated) SGRAnimate(SGRMotionFade, ^{ self->_mirrorView.alpha = alpha; }, nil);
    else _mirrorView.alpha = alpha;
}

- (void)showPlaceholder {
    _coverView.image = nil;
    _mirrorView.image = nil;
    _titleLabel.text = @" ";
    _subtitleLabel.text = @" ";
}

- (void)prepareForReuse {
    [super prepareForReuse];
    _coverView.image = nil;
    _mirrorView.image = nil;
    _mirrorView.alpha = 0;
    _titleLabel.text = nil;
    _subtitleLabel.text = nil;
    _card = nil;
    _motionKey = nil;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    CGFloat scale = highlighted ? 0.97 : 1;
    SGRAnimate(SGRMotionPress, ^{
        self.contentView.transform = CGAffineTransformMakeScale(scale, scale);
    }, nil);
}

@end

#pragma mark - hero

@interface SGRHomeHero ()
@property (nonatomic, strong) UICollectionView *collection;
@property (nonatomic, strong) UICollectionViewFlowLayout *flow;
@property (nonatomic, strong) CAGradientLayer *field;
@property (nonatomic, weak) UIView *shelf;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSMutableArray<SGRHomePick *> *picks;
@property (nonatomic, strong) NSArray<SGRHomePick *> *snapshot;
@property (nonatomic, strong) NSMapTable<UIImage *, UIColor *> *colors;
@property (nonatomic, strong) NSMapTable<UIImage *, UIImage *> *mirrors;
@property (nonatomic, strong) NSMutableSet<UIImage *> *asked;
@property (nonatomic, strong) NSMutableSet<UIImage *> *mirrorsAsked;
@property (nonatomic) NSInteger centered;
@property (nonatomic) BOOL standingIn;
@property (nonatomic) BOOL fieldPainted;
@end

static SGRHomeHero *sharedHero;

@implementation SGRHomeHero

+ (SGRHomeHero *)shared {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ sharedHero = [[SGRHomeHero alloc] initWithFrame:CGRectZero]; });
    return sharedHero;
}

+ (CGFloat)heightForWidth:(CGFloat)width {
    CGFloat card = width * kHeroDefaults.cardWidth;
    CGFloat height = card * kHeroDefaults.cardAspect + kHeroDefaults.topInset + kHeroDefaults.bottomInset;
    return round(MIN(MAX(height, 220), 380));
}

+ (BOOL)enabled {
    return SGFlag(SGRHomeTopPicks, NO);
}

+ (NSString *)shelfKey {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *list = [defaults stringForKey:SGRHomeTopPicksSections];
    if (list.length) {
        NSString *first = [[list componentsSeparatedByString:@","] firstObject];
        first = [first stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (first.length) return [SGRHomeSectionReader keyOfSectionID:first];
    }
    NSString *one = [defaults stringForKey:SGRHomeTopPicksSection];
    if (one.length) return [SGRHomeSectionReader keyOfSectionID:one];
    return @"toppicks";
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.clipsToBounds = YES;
    _picks = [NSMutableArray array];
    _colors = [NSMapTable strongToStrongObjectsMapTable];
    _mirrors = [NSMapTable strongToStrongObjectsMapTable];
    _asked = [NSMutableSet set];
    _mirrorsAsked = [NSMutableSet set];
    _centered = -1;

    _field = [CAGradientLayer layer];
    _field.colors = @[(id)[UIColor.blackColor colorWithAlphaComponent:kHeroDefaults.fieldAlpha].CGColor, (id)UIColor.clearColor.CGColor];
    _field.locations = @[@0, @1];
    [self.layer insertSublayer:_field atIndex:0];

    _flow = [UICollectionViewFlowLayout new];
    _flow.scrollDirection = UICollectionViewScrollDirectionHorizontal;
    _flow.minimumLineSpacing = SGRGrid * 2;
    _flow.sectionInset = UIEdgeInsetsMake(kHeroDefaults.topInset, kHeroDefaults.sideInset, kHeroDefaults.bottomInset, kHeroDefaults.sideInset);

    _collection = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:_flow];
    _collection.backgroundColor = UIColor.clearColor;
    _collection.showsHorizontalScrollIndicator = NO;
    _collection.decelerationRate = UIScrollViewDecelerationRateFast;
    _collection.dataSource = self;
    _collection.delegate = self;
    _collection.clipsToBounds = NO;
    [_collection registerClass:SGRHomePickCell.class forCellWithReuseIdentifier:@"pick"];
    [self addSubview:_collection];
    return self;
}

- (NSString *)shelfName { return self.name; }
- (BOOL)shelfIsLoading { return self.standingIn || self.picks.count == 0; }

- (void)showShelf:(UIView *)shelf named:(NSString *)name {
    self.shelf = shelf;
    self.name = [name copy] ?: @"";
    [self refresh];
}

- (void)refreshSoon {
    [self performSelector:@selector(refresh) withObject:nil afterDelay:0];
}

- (void)refresh {
    NSArray<UICollectionViewCell *> *cells = [self orderedCells];
    NSMutableArray<SGRHomePick *> *picks = [NSMutableArray array];
    [cells enumerateObjectsUsingBlock:^(UICollectionViewCell *cell, NSUInteger index, BOOL *stop) {
        SGRHomePick *pick = [self read:cell at:(NSInteger)index];
        if (!pick) return;
        for (SGRHomePick *other in picks) if ([other isEqual:pick]) return;
        [picks addObject:pick];
    }];

    if (picks.count) {
        self.standingIn = NO;
        self.snapshot = picks;
    } else if (SGFlag(SGRHomeSnapshot, NO) && self.snapshot.count) {
        picks = [self.snapshot mutableCopy];
    } else if (!self.picks.count) {
        picks = [[self standInPicks] mutableCopy];
        self.standingIn = YES;
    } else {
        return;
    }
    // The shelf lays out on every pass of Home's list: reload only when the cards really changed, or the
    // hero would jump back to its first card as it scrolls.
    BOOL same = picks.count == self.picks.count;
    for (NSUInteger i = 0; same && i < picks.count; i++) {
        if (![picks[i] isEqual:self.picks[i]] || picks[i].image != self.picks[i].image) same = NO;
    }
    if (same) {
        [self paintField];
        return;
    }
    self.picks = picks;
    [self.collection reloadData];
    [self updateCentered];
    [self paintField];
}

- (NSArray<UICollectionViewCell *> *)orderedCells {
    if (![self.shelf isKindOfClass:UICollectionView.class]) return @[];
    UICollectionView *shelf = (UICollectionView *)self.shelf;
    return [shelf.visibleCells sortedArrayUsingComparator:^NSComparisonResult(UICollectionViewCell *a, UICollectionViewCell *b) {
        return [[shelf indexPathForCell:a] compare:[shelf indexPathForCell:b]];
    }];
}

- (SGRHomePick *)read:(UIView *)cell at:(NSInteger)index {
    if (!cell) return nil;
    UILabel *title = titleIn(cell);
    UILabel *artist = artistIn(cell);
    UIImageView *cover = coverIn(cell);
    if (!title.text.length && !cover.image) return nil;
    SGRHomePick *pick = [SGRHomePick new];
    pick.title = title.text ?: @"";
    pick.subtitle = artist.text ?: @"";
    pick.artist = artist.text;
    pick.album = title.text;
    pick.label = cell.accessibilityIdentifier.length ? cell.accessibilityIdentifier : [NSString stringWithFormat:@"%@|%@", pick.title, pick.artist ?: @""];
    pick.image = cover.image;
    return pick;
}

- (NSArray<SGRHomeStandIn *> *)standIns {
    NSMutableArray<SGRHomeStandIn *> *standIns = [NSMutableArray array];
    UIColor *colors[] = { [UIColor colorWithRed:0.30 green:0.18 blue:0.42 alpha:1], [UIColor colorWithRed:0.14 green:0.28 blue:0.40 alpha:1], [UIColor colorWithRed:0.34 green:0.24 blue:0.16 alpha:1] };
    for (NSUInteger i = 0; i < (NSUInteger)kHeroDefaults.standInCount; i++) {
        SGRHomeStandIn *standIn = [SGRHomeStandIn new];
        standIn.label = [NSString stringWithFormat:@"stand-in-%lu", (unsigned long)i];
        standIn.title = @"Top picks";
        standIn.subtitle = @"Just a moment";
        standIn.color = colors[i % 3];
        [standIns addObject:standIn];
    }
    return standIns;
}

- (NSArray<SGRHomePick *> *)standInPicks {
    NSMutableArray<SGRHomePick *> *picks = [NSMutableArray array];
    for (SGRHomeStandIn *standIn in [self standIns]) {
        SGRHomePick *pick = [SGRHomePick new];
        pick.title = standIn.title;
        pick.subtitle = standIn.subtitle;
        pick.label = standIn.label;
        pick.image = standIn.image;
        pick.standIn = YES;
        [picks addObject:pick];
    }
    return picks;
}

- (void)takeStandIns {
    self.standingIn = NO;
}

#pragma mark colour, mirror, field

- (UIColor *)colorFor:(SGRHomePick *)pick {
    UIImage *image = pick.image;
    if (!image) return SGRNeutralField();
    UIColor *known = [self.colors objectForKey:image];
    if (known) return known;
    if (![self.asked containsObject:image]) {
        [self.asked addObject:image];
        __weak SGRHomeHero *weakSelf = self;
        [SGRPalette tintForImage:image surface:SGRNeutralField() completion:^(UIColor *tint) {
            SGRHomeHero *strong = weakSelf;
            if (!strong) return;
            if (tint) [strong.colors setObject:tint forKey:image];
            [strong paintField];
        }];
    }
    return SGRNeutralField();
}

- (UIImage *)mirrorOf:(SGRHomePick *)pick {
    if (!SGFlag(SGRHomeMirror, NO) || !pick.image) return nil;
    UIImage *known = [self.mirrors objectForKey:pick.image];
    if (known) return known;
    if ([self.mirrorsAsked containsObject:pick.image]) return nil;
    [self.mirrorsAsked addObject:pick.image];
    UIImage *made = mirrored(pick.image);
    if (made) [self.mirrors setObject:made forKey:pick.image];
    return made;
}

- (SGRHomePick *)centeredPick {
    if (self.centered < 0 || self.centered >= (NSInteger)self.picks.count) return self.picks.firstObject;
    return self.picks[(NSUInteger)self.centered];
}

// Speed 0 Slow, 1 Normal, 2 Fast: the pace the field's colour takes to change, and the pulse with it.
static NSTimeInterval fieldDuration(void) {
    switch (SGInt(SGRHomeSongColorSpeed, 1)) {
        case 0: return 0.6;
        case 2: return 0.18;
        default: return 0.35;
    }
}

- (void)paintField {
    // songColor takes the place of the colour behind Top picks, so either switch keeps it.
    if (!SGFlag(SGRHomeTopPicksColor, YES) && !SGFlag(SGRHomeSongColor, NO)) {
        self.field.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor];
        [self.field removeAnimationForKey:@"pulse"];
        return;
    }
    SGRHomePick *pick = [self centeredPick];
    UIColor *color = pick ? [self colorFor:pick] : SGRNeutralField();
    UIColor *top = [SGRFieldColorFor(color) colorWithAlphaComponent:kHeroDefaults.fieldAlpha];
    [CATransaction begin];
    [CATransaction setAnimationDuration:fieldDuration()];
    self.field.colors = @[(id)top.CGColor, (id)UIColor.clearColor.CGColor];
    [CATransaction commit];

    if (SGFlag(SGRHomeSongColorPulse, NO)) {
        if (![self.field animationForKey:@"pulse"]) {
            CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
            pulse.fromValue = @0.72;
            pulse.toValue = @1;
            pulse.duration = fieldDuration() * 2;
            pulse.autoreverses = YES;
            pulse.repeatCount = HUGE_VALF;
            [self.field addAnimation:pulse forKey:@"pulse"];
        }
    } else {
        [self.field removeAnimationForKey:@"pulse"];
    }
}

#pragma mark layout

- (void)layoutSubviews {
    [super layoutSubviews];
    self.collection.frame = self.bounds;
    CGFloat width = self.bounds.size.width - kHeroDefaults.sideInset * 2;
    CGFloat height = self.bounds.size.height - kHeroDefaults.topInset - kHeroDefaults.bottomInset;
    CGSize size = CGSizeMake(round(width * kHeroDefaults.cardWidth), round(height));
    if (!CGSizeEqualToSize(self.flow.itemSize, size)) self.flow.itemSize = size;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.field.frame = self.bounds;
    [CATransaction commit];
}

#pragma mark aim

- (void)aimAt:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.picks.count) return;
    [self.collection scrollToItemAtIndexPath:[NSIndexPath indexPathForItem:index inSection:0] atScrollPosition:UICollectionViewScrollPositionCenteredHorizontally animated:YES];
    self.centered = index;
    [self paintField];
}

- (void)aimSoon:(NSInteger)index {
    dispatch_async(dispatch_get_main_queue(), ^{ [self aimAt:index]; });
}

- (void)updateCentered {
    if (!self.collection.bounds.size.width) return;
    CGPoint middle = CGPointMake(self.collection.contentOffset.x + self.collection.bounds.size.width / 2, self.collection.bounds.size.height / 2);
    NSIndexPath *index = [self.collection indexPathForItemAtPoint:middle];
    NSInteger item = index ? index.item : (self.picks.count ? 0 : -1);
    if (item == self.centered) return;
    self.centered = item;
    [self paintField];
    if (item >= 0 && item < (NSInteger)self.picks.count) {
        SGRHomePick *pick = self.picks[(NSUInteger)item];
        [self mirrorOf:pick];
    }
}

#pragma mark collection

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section {
    return (NSInteger)self.picks.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    SGRHomePickCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"pick" forIndexPath:indexPath];
    SGRHomePick *pick = self.picks[(NSUInteger)indexPath.item];
    if (!pick.image) [cell showPlaceholder];
    cell.title.text = pick.title;
    cell.subtitle.text = pick.subtitle;
    cell.cover.image = pick.image;
    cell.card = pick.label;
    [cell setPlate:[self colorFor:pick] tinted:SGFlag(SGRHomeTopPicksColor, YES) animated:NO];
    [cell setMirrorImage:[self mirrorOf:pick] animated:NO];
    return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    NSArray<UICollectionViewCell *> *cells = [self orderedCells];
    if (indexPath.item >= (NSInteger)cells.count) return;
    UICollectionViewCell *source = cells[(NSUInteger)indexPath.item];
    if ([source isKindOfClass:UIControl.class]) [(UIControl *)source sendActionsForControlEvents:UIControlEventTouchUpInside];
    else [source accessibilityActivate];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    [self updateCentered];
}

- (void)scrollViewWillEndDragging:(UIScrollView *)scrollView withVelocity:(CGPoint)velocity targetContentOffset:(inout CGPoint *)targetContentOffset {
    CGFloat middle = targetContentOffset->x + scrollView.bounds.size.width / 2;
    NSIndexPath *best = nil;
    CGFloat distance = CGFLOAT_MAX;
    for (NSIndexPath *index in self.collection.indexPathsForVisibleItems) {
        UICollectionViewLayoutAttributes *attributes = [self.collection layoutAttributesForItemAtIndexPath:index];
        CGFloat d = fabs(attributes.center.x - middle);
        if (d < distance) { distance = d; best = index; }
    }
    if (!best) return;
    UICollectionViewLayoutAttributes *attributes = [self.collection layoutAttributesForItemAtIndexPath:best];
    targetContentOffset->x = attributes.center.x - scrollView.bounds.size.width / 2;
}

@end
