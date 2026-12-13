// Search redesign: the settings page's picture of Search. It is a small, live sketch rather than a
// screenshot: the field, the suggestion chips, the category cards and the top result card are drawn
// from the same tokens the page uses, so a switch changes the picture beside it. `show:` picks the
// categories or the results, and `switched:` cycles what the top card shows.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

static UIColor *cardColour(NSUInteger index) {
    NSArray<UIColor *> *colours = @[
        [UIColor colorWithRed:0.36 green:0.20 blue:0.55 alpha:1],
        [UIColor colorWithRed:0.12 green:0.34 blue:0.38 alpha:1],
        [UIColor colorWithRed:0.48 green:0.22 blue:0.20 alpha:1],
        [UIColor colorWithRed:0.20 green:0.28 blue:0.48 alpha:1],
    ];
    return colours[index % colours.count];
}

@implementation SGRSearchPreviewCard {
    UIView *_page;
    UIView *_field;
    UILabel *_placeholder;
    UIView *_chips;
    UIView *_browse;
    NSArray<UIView *> *_tops;
    UIView *_videos;
    BOOL _onCategories;
    CGFloat _offset;
    NSMutableSet<UIView *> *_leaving;
}

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 320, 180)])) return nil;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = SGRRadiusCard;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.backgroundColor = [UIColor colorWithWhite:0.06 alpha:1];
    self.userInteractionEnabled = YES;

    _page = [UIView new];
    _page.userInteractionEnabled = NO;
    [self addSubview:_page];

    _field = [UIView new];
    _field.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    _field.layer.cornerRadius = 14;
    _field.layer.cornerCurve = kCACornerCurveContinuous;
    [_page addSubview:_field];

    _placeholder = [UILabel new];
    _placeholder.text = @"Search";
    _placeholder.textColor = SGRSecondary();
    _placeholder.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    [_field addSubview:_placeholder];

    _chips = [UIView new];
    [_page addSubview:_chips];
    for (NSUInteger i = 0; i < 3; i++) {
        UIView *chip = [UIView new];
        chip.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
        chip.layer.cornerRadius = 9;
        [_chips addSubview:chip];
    }

    _browse = [UIView new];
    [_page addSubview:_browse];
    for (NSUInteger i = 0; i < 4; i++) {
        UIView *card = [UIView new];
        card.backgroundColor = cardColour(i);
        card.layer.cornerRadius = SGRRadiusCover;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        [_browse addSubview:card];
    }

    NSMutableArray *tops = [NSMutableArray array];
    for (NSUInteger i = 0; i < 4; i++) {
        UIView *top = [UIView new];
        top.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
        top.layer.cornerRadius = SGRRadiusThumb;
        top.layer.cornerCurve = kCACornerCurveContinuous;
        top.hidden = i > 0;
        [_page addSubview:top];
        [tops addObject:top];
    }
    _tops = tops;

    _videos = [UIView new];
    _videos.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _videos.layer.cornerRadius = SGRRadiusCover;
    _videos.hidden = YES;
    [_page addSubview:_videos];

    _leaving = [NSMutableSet set];
    _onCategories = YES;
    [self show:YES];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _page.frame = bounds;
    CGFloat margin = 12;
    _field.frame = CGRectMake(margin, margin, bounds.size.width - margin * 2, 28);
    _placeholder.frame = CGRectMake(10, 0, CGRectGetWidth(_field.frame) - 20, 28);
    CGFloat chipY = CGRectGetMaxY(_field.frame) + 8;
    CGFloat chipX = margin;
    for (UIView *chip in _chips.subviews) {
        CGFloat width = 48 + (chip.tag * 14);
        chip.frame = CGRectMake(chipX, 0, width, 18);
        chipX += width + 6;
    }
    _chips.frame = CGRectMake(margin, chipY, bounds.size.width - margin * 2, 18);

    CGFloat contentY = CGRectGetMaxY(_chips.frame) + 10;
    CGFloat contentHeight = bounds.size.height - contentY - margin;
    _browse.frame = CGRectMake(margin, contentY, bounds.size.width - margin * 2, contentHeight);
    CGFloat gap = 8;
    CGFloat cardWidth = (CGRectGetWidth(_browse.frame) - gap) / 2;
    CGFloat cardHeight = (contentHeight - gap) / 2;
    [_browse.subviews enumerateObjectsUsingBlock:^(UIView *card, NSUInteger index, BOOL *stop) {
        card.frame = CGRectMake((index % 2) * (cardWidth + gap), (index / 2) * (cardHeight + gap), cardWidth, cardHeight);
    }];

    _videos.frame = CGRectMake(margin, contentY, bounds.size.width - margin * 2, 44);
    [_tops enumerateObjectsUsingBlock:^(UIView *top, NSUInteger index, BOOL *stop) {
        top.frame = CGRectMake(margin, contentY + index * 44, bounds.size.width - margin * 2, 36);
    }];
}

- (void)show:(BOOL)categories {
    _onCategories = categories;
    _browse.hidden = !categories;
    _videos.hidden = YES;
    for (UIView *top in _tops) top.hidden = categories;
    [self setNeedsLayout];
}

- (BOOL)podcastsShown {
    return !_onCategories;
}

- (BOOL)videosShown {
    return !_videos.hidden;
}

- (void)switched:(id)sender {
    _onCategories = !_onCategories;
    [self show:_onCategories];
}

- (void)point:(UIGestureRecognizer *)gesture {
    CGPoint point = [gesture locationInView:self];
    _offset = point.y;
    NSInteger index = MAX(0, MIN((NSInteger)(point.y / 44), (NSInteger)_tops.count - 1));
    [_tops enumerateObjectsUsingBlock:^(UIView *top, NSUInteger i, BOOL *stop) {
        top.hidden = self->_onCategories || (NSInteger)i != index;
    }];
}

@end
