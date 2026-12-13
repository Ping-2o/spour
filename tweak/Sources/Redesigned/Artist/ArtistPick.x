// Artist redesign: the artist pick as the Music app draws it -- a card under the header, its cover, a
// caption, a title and a note -- instead of Spotify's own row. Spotify's pick stays where it is (its
// cell is the one holding element-Pinned_Item-, or the pinned item view, an identifier that does not
// depend on the language); the
// card is drawn over it, the original turned invisible and fired by the card, so the pick opens
// wherever Spotify's opened. musicLayout brings Spotify's own row back.
//
// What the card reads is what the pick is showing: the largest picture for its cover, and its labels,
// the one with the largest font as the title, the smallest as the caption, the rest as the note.
//
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Artist.h"

static const CGFloat kCover = 52, kPad = 10, kGap = 12;

#pragma mark - the layout's state

// One pick: the page it is on, the list, the cell's path, what was read from it, and the card drawn
// over it. Chroma's holds more of the page's layout; here the card is the layout's only part.
@interface SGRArtistLayout : NSObject
@property (nonatomic, weak) UIView *page;
@property (nonatomic, weak) UIView *pick;
@property (nonatomic, weak) UICollectionView *list;
@property (nonatomic, strong) NSIndexPath *path;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, weak) UILabel *titleLabel;
@property (nonatomic, weak) UIView *card;
@property (nonatomic) BOOL announced;
@property (nonatomic) BOOL refreshing;
@property (nonatomic) NSInteger refreshes;
@end

@implementation SGRArtistLayout
@end

#pragma mark - the slot

// Where the card sits: it takes the touches on the card and leaves the rest of the cell to Spotify.
@interface SGRArtistSlotView : UIView
@end

@implementation SGRArtistSlotView
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}
@end

#pragma mark - the card

@interface SGRArtistPickCardView : UIControl
@property (nonatomic, weak) SGRArtistLayout *layout;
@property (nonatomic, readonly) UIImageView *cover;
- (void)showCaption:(NSString *)caption title:(NSString *)title line:(NSString *)line note:(NSString *)note cover:(UIImage *)cover;
- (CGFloat)sgr_clipTop;
@end

@implementation SGRArtistPickCardView {
    UIView *_fill;
    UIImageView *_cover;
    UIImageView *_chevron;
    UILabel *_caption, *_title, *_note;
    CALayer *_clip;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.clipsToBounds = NO;

    _fill = [UIView new];
    _fill.userInteractionEnabled = NO;
    _fill.backgroundColor = SGRElevated(SGRNeutralField());
    _fill.layer.cornerRadius = SGRRadiusCard;
    _fill.layer.cornerCurve = kCACornerCurveContinuous;
    [self insertSubview:_fill atIndex:0];

    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = SGRRadiusCover;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _cover.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.08];
    [self addSubview:_cover];

    _caption = [UILabel new];
    _caption.font = SGRFont(UIFontTextStyleCaption2, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    _caption.textColor = SGRTertiary();
    [self addSubview:_caption];

    _title = [UILabel new];
    _title.font = SGRFont(UIFontTextStyleHeadline, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge);
    _title.textColor = SGRPrimary();
    [self addSubview:_title];

    _note = [UILabel new];
    _note.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryLarge);
    _note.textColor = SGRSecondary();
    [self addSubview:_note];

    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = SGRTertiary();
    _chevron.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_chevron];

    _clip = [CALayer layer];
    _clip.masksToBounds = YES;
    self.layer.mask = _clip;
    return self;
}

- (void)showCaption:(NSString *)caption title:(NSString *)title line:(NSString *)line note:(NSString *)note cover:(UIImage *)cover {
    _caption.text = caption.length ? caption.uppercaseString : nil;
    _title.text = title;
    _note.text = note;
    if (cover) _cover.image = cover;
    [self setNeedsLayout];
}

- (CGFloat)sgr_clipTop {
    return 0;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.8 : 1;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _fill.frame = bounds;
    _clip.frame = bounds;
    _clip.cornerRadius = SGRRadiusCard;
    _cover.frame = CGRectMake(kPad, (bounds.size.height - kCover) / 2, kCover, kCover);
    CGFloat x = CGRectGetMaxX(_cover.frame) + kGap;
    CGFloat width = bounds.size.width - x - kPad - 20;
    _caption.frame = CGRectMake(x, kPad + 2, width, 13);
    _title.frame = CGRectMake(x, CGRectGetMaxY(_caption.frame) + 2, width, 20);
    _note.frame = CGRectMake(x, CGRectGetMaxY(_title.frame) + 1, width, 16);
    _chevron.frame = CGRectMake(bounds.size.width - kPad - 10, (bounds.size.height - 14) / 2, 10, 14);
}

@end

#pragma mark - the pick

static char kLayoutKey, kSlotKey, kPickKey, kPickFallbackKey;

// The pick's cell: CreatorPageImpl's own element identifier, or the pinned item's view.
static UIView *pickIn(UIView *cell) {
    return SGRFindByIdentifier(cell, @"element-Pinned_Item-*", &kPickKey)
        ?: SGRFindByIdentifier(cell, @"PinnedItemUI*", &kPickFallbackKey);
}

static NSString *trimmed(NSString *text) {
    NSString *clean = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return clean.length ? clean : nil;
}

// The pick's own content: the largest picture with an image, and its labels by font size -- the title the
// largest, the caption the smallest, the note the one between.
static void readPick(UIView *pick, SGRArtistLayout *layout, SGRArtistPickCardView *card) {
    __block UIImage *cover = nil;
    __block CGFloat coverArea = 0;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    SGForEachView(pick, ^(UIView *v) {
        if ([v isKindOfClass:UIImageView.class]) {
            UIImage *image = ((UIImageView *)v).image;
            CGRect frame = [v convertRect:v.bounds toView:pick];
            CGFloat area = CGRectGetWidth(frame) * CGRectGetHeight(frame);
            if (image && area > coverArea) { cover = image; coverArea = area; }
        } else if ([v isKindOfClass:UILabel.class] && trimmed(((UILabel *)v).text)) {
            [labels addObject:(UILabel *)v];
        }
    });
    [labels sortUsingComparator:^NSComparisonResult(UILabel *a, UILabel *b) {
        return a.font.pointSize > b.font.pointSize ? NSOrderedAscending : NSOrderedDescending;
    }];
    NSString *title = labels.count ? trimmed(labels.firstObject.text) : nil;
    NSString *caption = labels.count > 1 ? trimmed(labels.lastObject.text) : nil;
    NSString *note = labels.count > 2 ? trimmed(labels[1].text) : nil;
    layout.title = title;
    layout.titleLabel = labels.firstObject;
    [card showCaption:caption title:title line:nil note:note cover:cover];
}

%hook _TtC12Element_List18CollectionViewCell
- (void)layoutSubviews {
    %orig;
    UICollectionViewCell *cell = (UICollectionViewCell *)self;
    UIView *page = SGRArtistPageOf(cell);
    UIView *pick = page ? pickIn(cell) : nil;
    SGRArtistSlotView *slot = objc_getAssociatedObject(cell, &kSlotKey);
    // musicLayout 1 is Spotify's own row; hidePick is the Music list's switch (ArtistSections.x).
    BOOL wanted = pick && SGFlag(SGRKeyArtistHidePick, NO) == NO && SGInt(SGRKeyArtistMusicLayout, 0) == 0;
    if (!wanted) {
        if (slot) slot.hidden = YES;
        // musicLayout 1 (or the pick switched away): Spotify's own row comes back as it was.
        if (pick && pick.alpha == 0) pick.alpha = 1;
        return;
    }

    SGRArtistLayout *layout = objc_getAssociatedObject(cell, &kLayoutKey);
    if (!layout) {
        layout = [SGRArtistLayout new];
        objc_setAssociatedObject(cell, &kLayoutKey, layout, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    layout.page = page;
    layout.pick = pick;
    for (UIView *v = cell.superview; v; v = v.superview) {
        if ([v isKindOfClass:UICollectionView.class]) { layout.list = (UICollectionView *)v; break; }
    }
    layout.refreshes++;

    if (!slot) {
        slot = [[SGRArtistSlotView alloc] initWithFrame:CGRectZero];
        [cell.contentView addSubview:slot];
        objc_setAssociatedObject(cell, &kSlotKey, slot, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    SGRArtistPickCardView *card = (SGRArtistPickCardView *)layout.card;
    if (!card) {
        card = [[SGRArtistPickCardView alloc] initWithFrame:CGRectZero];
        card.layout = layout;
        __weak UICollectionViewCell *weakCell = cell;
        [card addAction:[UIAction actionWithHandler:^(__kindof UIAction *action) {
            UIView *original = pickIn(weakCell);
            if (original) SGRActivate(original);
        }] forControlEvents:UIControlEventTouchUpInside];
        [slot addSubview:card];
        layout.card = card;
    }

    // The card sits over Spotify's pick, which stays there for its height and its action but is not drawn.
    CGRect frame = [pick convertRect:pick.bounds toView:cell.contentView];
    slot.hidden = NO;
    if (!CGRectEqualToRect(slot.frame, frame)) slot.frame = frame;
    card.frame = CGRectMake(0, 0, CGRectGetWidth(frame), CGRectGetHeight(frame));
    if (!layout.announced) {
        layout.announced = YES;
        SGLog(@"redesign artist: the pick card over %.0fx%.0f", CGRectGetWidth(frame), CGRectGetHeight(frame));
    }
    readPick(pick, layout, card);
    pick.alpha = 0;
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC12Element_List18CollectionViewCell"]);
}
