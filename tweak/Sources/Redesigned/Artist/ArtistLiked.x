// Artist redesign: the liked songs row above Popular, given the redesign's heart, its count and its
// chevron over the covers Spotify draws there. The row is Spotify's (Components.UI.LikedSongs.Row,
// Native/Artist/Artist.x); the chip is the redesign's, and it fires the row rather than a link of its
// own, so a tap goes wherever Spotify's row goes -- Liked Songs -- with Spotify's own navigation.
//
// likedStyle picks the chip's look: 0 the heart and the count, 1 the covers too, 2 the covers and the
// chevron. The count is whatever number the row is showing, and no count when it shows none.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Artist.h"

static const NSInteger kMaxCovers = 3;
static const CGFloat kChipHeight = 28, kCoverSide = 20, kCoverOverlap = 7, kGlyph = 16, kGap = 5, kChipInset = 8;

#pragma mark - the row's state

@interface SGRArtistLiked : NSObject
@property (nonatomic, weak) UIView *row;
@property (nonatomic) NSInteger count;
@property (nonatomic, strong) NSArray<UIImage *> *covers;
@property (nonatomic, weak) UIView *decor;
@end

@implementation SGRArtistLiked
@end

#pragma mark - the covers, the heart and the count

@implementation SGRArtistLikedDecor {
    NSMutableArray<UIImageView *> *_coverViews;
    UIImageView *_heart, *_chevron;
    UILabel *_count;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    _coverViews = [NSMutableArray array];

    _heart = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"heart.fill"]];
    _heart.tintColor = SGRAccent();
    _heart.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_heart];

    _count = [UILabel new];
    _count.font = SGRMonospacedDigitsFont(SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge));
    _count.textColor = SGRSecondary();
    [self addSubview:_count];

    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = SGRTertiary();
    _chevron.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_chevron];
    self.showsChevron = YES;
    return self;
}

- (void)showCovers:(NSArray<UIImage *> *)covers {
    while (_coverViews.count < covers.count && _coverViews.count < kMaxCovers) {
        UIImageView *view = [UIImageView new];
        view.contentMode = UIViewContentModeScaleAspectFill;
        view.clipsToBounds = YES;
        view.layer.cornerRadius = kCoverSide / 3;
        view.layer.cornerCurve = kCACornerCurveContinuous;
        view.layer.borderWidth = 1;
        view.layer.borderColor = UIColor.blackColor.CGColor;
        [self insertSubview:view atIndex:0];
        [_coverViews addObject:view];
    }
    [_coverViews enumerateObjectsUsingBlock:^(UIImageView *view, NSUInteger index, BOOL *stop) {
        view.hidden = index >= covers.count || !self.showsCovers;
        if (index < covers.count) view.image = covers[index];
    }];
}

- (void)setShowsCovers:(BOOL)shows {
    _showsCovers = shows;
    for (UIImageView *view in _coverViews) view.hidden = !shows || !view.image;
    [self setNeedsLayout];
}

- (void)setShowsChevron:(BOOL)shows {
    _showsChevron = shows;
    _chevron.hidden = !shows;
    [self setNeedsLayout];
}

- (void)showCount:(NSInteger)count covers:(NSArray<UIImage *> *)covers {
    _count.text = count > 0 ? @(count).stringValue : nil;
    [self showCovers:covers];
    [self setNeedsLayout];
}

- (CGFloat)wantedWidth {
    CGFloat width = 0;
    NSInteger shown = self.showsCovers ? MIN((NSInteger)_coverViews.count, kMaxCovers) : 0;
    if (shown > 0) width = kCoverSide + (shown - 1) * (kCoverSide - kCoverOverlap) + kGap;
    width += kGlyph;
    if (_count.text.length) width += kGap + [_count sizeThatFits:CGSizeMake(CGFLOAT_MAX, kChipHeight)].width;
    if (self.showsChevron) width += kGap + kGlyph;
    return ceil(width);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat mid = CGRectGetHeight(self.bounds) / 2, x = 0;
    if (self.showsCovers) {
        for (UIImageView *view in _coverViews) {
            if (view.hidden) continue;
            view.frame = CGRectMake(x, mid - kCoverSide / 2, kCoverSide, kCoverSide);
            x += kCoverSide - kCoverOverlap;
        }
        if (x > 0) x += kCoverOverlap + kGap;
    }
    _heart.frame = CGRectMake(x, mid - kGlyph / 2, kGlyph, kGlyph);
    x += kGlyph;
    if (_count.text.length) {
        CGSize size = [_count sizeThatFits:CGSizeMake(CGFLOAT_MAX, kChipHeight)];
        _count.frame = CGRectMake(x + kGap, mid - size.height / 2, size.width, size.height);
        x += kGap + size.width;
    }
    _chevron.frame = CGRectMake(x + kGap, mid - kGlyph / 2, kGlyph, kGlyph);
}

@end

#pragma mark - the chip

@interface SGRArtistLikedChip : UIControl
@property (nonatomic, weak) UIView *page;
- (void)showCount:(NSInteger)count covers:(NSArray<UIImage *> *)covers style:(NSInteger)style;
- (CGFloat)wantedWidth;
@end

@implementation SGRArtistLikedChip {
    SGRArtistLikedDecor *_decor;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _decor = [[SGRArtistLikedDecor alloc] initWithFrame:self.bounds];
    _decor.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_decor];
    [self addTarget:self action:@selector(sgr_tap) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)showCount:(NSInteger)count covers:(NSArray<UIImage *> *)covers style:(NSInteger)style {
    _decor.showsCovers = style >= 1;
    _decor.showsChevron = style >= 2;
    [_decor showCount:count covers:covers];
    [self setNeedsLayout];
}

- (CGFloat)wantedWidth {
    return [_decor wantedWidth];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _decor.frame = self.bounds;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.55 : 1;
}

// The row is the control: the chip takes the tap and gives it to Spotify's own row.
- (void)sgr_tap {
    if (self.page) SGRActivate(self.page);
}

@end

#pragma mark - the row

static char kLikedKey, kChipKey, kRowKey, kRowFallbackKey;

// The liked songs row: CreatorPageImpl's own element identifier, or the liked songs view.
static UIView *likedRowIn(UIView *cell) {
    return SGRFindByIdentifier(cell, @"element-Liked_Songs-*", &kRowKey)
        ?: SGRFindByIdentifier(cell, @"Components.UI.LikedSongs.Row*", &kRowFallbackKey);
}

// The first number a label of the row is showing, or 0.
static NSInteger numberIn(NSString *text) {
    NSMutableString *digits = [NSMutableString string];
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if ([[NSCharacterSet decimalDigitCharacterSet] characterIsMember:c]) [digits appendFormat:@"%C", c];
        else if (digits.length) break;
    }
    return digits.length ? digits.integerValue : 0;
}

static void decorate(UICollectionViewCell *cell, UIView *row) {
    SGRArtistLiked *liked = objc_getAssociatedObject(cell, &kLikedKey);
    if (!liked) {
        liked = [SGRArtistLiked new];
        objc_setAssociatedObject(cell, &kLikedKey, liked, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    liked.row = row;

    // What the row is showing: its covers, in the order they sit, and the first count it names.
    NSMutableArray<UIImageView *> *coverViews = [NSMutableArray array];
    __block NSInteger count = 0;
    __block UILabel *title = nil;
    SGForEachView(row, ^(UIView *v) {
        if ([v isKindOfClass:UIImageView.class] && ((UIImageView *)v).image && coverViews.count < kMaxCovers) {
            [coverViews addObject:(UIImageView *)v];
        } else if ([v isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)v;
            if (!count) count = numberIn(label.text ?: @"");
            if (!title || CGRectGetMaxX(label.frame) > CGRectGetMaxX(title.frame)) title = label;
        }
    });
    NSMutableArray<UIImage *> *covers = [NSMutableArray array];
    for (UIImageView *view in coverViews) [covers addObject:view.image];
    liked.count = count;
    liked.covers = covers;

    SGRArtistLikedChip *chip = objc_getAssociatedObject(cell, &kChipKey);
    if (!chip) {
        chip = [[SGRArtistLikedChip alloc] initWithFrame:CGRectZero];
        [cell.contentView addSubview:chip];
        objc_setAssociatedObject(cell, &kChipKey, chip, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    chip.page = row;
    chip.hidden = NO;
    [chip showCount:count covers:covers style:SGInt(SGRKeyArtistLikedStyle, 1)];
    liked.decor = chip;

    // After the row's title, before whatever Spotify put at its end.
    CGRect titleFrame = title ? [title convertRect:title.bounds toView:cell.contentView] : [row convertRect:row.bounds toView:cell.contentView];
    CGRect rowFrame = [row convertRect:row.bounds toView:cell.contentView];
    CGFloat width = [chip wantedWidth];
    CGFloat x = CGRectGetMaxX(titleFrame) + kChipInset;
    CGFloat limit = CGRectGetMaxX(rowFrame) - width - kChipInset;
    chip.frame = CGRectMake(MIN(x, MAX(CGRectGetMinX(rowFrame), limit)),
                            CGRectGetMidY(rowFrame) - kChipHeight / 2, width, kChipHeight);
}

%hook _TtC12Element_List18CollectionViewCell
- (void)layoutSubviews {
    %orig;
    UICollectionViewCell *cell = (UICollectionViewCell *)self;
    UIView *row = SGRArtistPageOf(cell) ? likedRowIn(cell) : nil;
    SGRArtistLikedChip *chip = objc_getAssociatedObject(cell, &kChipKey);
    if (row) decorate(cell, row);
    else if (chip) chip.hidden = YES;
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC12Element_List18CollectionViewCell"]);
}
