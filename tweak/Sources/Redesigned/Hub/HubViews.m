// The Hub's small pieces: a press, the make tile, a news notice, the Discord row, the drawn chrome,
// the curve and the week's bars, a phone's screen, the release card, the news carousel, a trend row,
// a pair cell, a view cell and a person's card. Every picture is drawn or a glyph: nothing here loads
// a remote image, and the only content is Shared/Hub's bundled set.
#import "Redesigned/Hub/Hub.h"

static UILabel *sgHubLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

static UIColor *sgHubCardFill(void) {
    return [UIColor colorWithWhite:1 alpha:0.08];
}

#pragma mark - press

@implementation SGHubPress

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.18 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction
                     animations:^{
        self.transform = highlighted ? CGAffineTransformMakeScale(0.97, 0.97) : CGAffineTransformIdentity;
        self.alpha = highlighted ? 0.85 : 1;
    } completion:nil];
}

@end

@implementation SGHubMake {
    CAShapeLayer *_border;
    UIImageView *_glyph;
}

+ (NSString *)words { return @"Make your own"; }

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _border = [CAShapeLayer layer];
    _border.fillColor = UIColor.clearColor.CGColor;
    _border.strokeColor = [SGRSecondary() colorWithAlphaComponent:0.6].CGColor;
    _border.lineWidth = 1;
    _border.lineDashPattern = @[ @5, @4 ];
    [self.layer addSublayer:_border];
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"plus"]];
    _glyph.tintColor = SGRSecondary();
    _glyph.contentMode = UIViewContentModeCenter;
    [self addSubview:_glyph];
    self.accessibilityLabel = SGHubMake.words;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _border.frame = self.bounds;
    _border.path = [UIBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:SGRRadiusCard].CGPath;
    _glyph.frame = self.bounds;
}

@end

#pragma mark - notice

@implementation SGHubNotice {
    UILabel *_message;
    UILabel *_when;
}

- (instancetype)initWithItem:(SGNewsItem *)item {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.backgroundColor = sgHubCardFill();
    self.layer.cornerRadius = SGRRadiusCard;
    _message = sgHubLabel(nil, SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _when = sgHubLabel(nil, SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRTertiary());
    [self addSubview:_message];
    [self addSubview:_when];
    self.item = item;
    return self;
}

- (void)setItem:(SGNewsItem *)item {
    _item = item;
    _message.text = item.headline ?: item.message;
    if (item.eventAt) {
        NSDateFormatter *formatter = [NSDateFormatter new];
        formatter.dateStyle = NSDateFormatterMediumStyle;
        formatter.timeStyle = NSDateFormatterNoStyle;
        _when.text = [formatter stringFromDate:item.eventAt];
    } else {
        _when.text = nil;
    }
    [self setNeedsLayout];
}

- (CGFloat)heightForWidth:(CGFloat)width {
    CGFloat pad = SGRGrid * 1.5;
    CGFloat textWidth = width - pad * 2;
    CGSize message = [_message sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)];
    CGSize when = [_when sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)];
    return pad * 2 + message.height + (when.height ? when.height + 2 : 0);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat pad = SGRGrid * 1.5;
    CGFloat width = CGRectGetWidth(self.bounds) - pad * 2;
    _message.frame = CGRectMake(pad, pad, width, 0);
    [_message sizeToFit];
    _message.frame = CGRectMake(pad, pad, width, CGRectGetHeight(_message.frame));
    _when.frame = CGRectMake(pad, CGRectGetMaxY(_message.frame) + 2, width,
                            MAX(0, CGRectGetHeight(self.bounds) - CGRectGetMaxY(_message.frame) - pad));
}

@end

#pragma mark - discord

@implementation SGHubDiscord {
    UIView *_icon;
    UILabel *_title;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"bubble.left.and.bubble.right.fill"]];
    ((UIImageView *)_icon).tintColor = SGRSecondary();
    _icon.contentMode = UIViewContentModeCenter;
    _title = sgHubLabel(@"Chroma on Discord", SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _title.numberOfLines = 1;
    [self addSubview:_icon];
    [self addSubview:_title];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = 24;
    _icon.frame = CGRectMake(0, (CGRectGetHeight(self.bounds) - side) / 2, side, side);
    _title.frame = CGRectMake(side + SGRGrid, 0, CGRectGetWidth(self.bounds) - side - SGRGrid, CGRectGetHeight(self.bounds));
}

@end

#pragma mark - the drawn chrome

@implementation SGHubChromeView {
    UIImageView *_cover;
    double _progress;
}

- (instancetype)initWithChrome:(SGHubChrome)chrome {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _chrome = chrome;
    self.backgroundColor = UIColor.clearColor;
    self.contentMode = UIViewContentModeRedraw;
    _cover = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note"]];
    _cover.tintColor = [SGRSecondary() colorWithAlphaComponent:0.8];
    _cover.contentMode = UIViewContentModeCenter;
    [self addSubview:_cover];
    return self;
}

- (void)setChrome:(SGHubChrome)chrome {
    _chrome = chrome;
    [self setNeedsDisplay];
}

- (void)drawPlayer:(double)progress { _progress = progress; [self setNeedsDisplay]; }
- (void)drawLyrics:(double)progress { _progress = progress; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    CGRect bounds = self.bounds;
    if (CGRectIsEmpty(bounds)) return;
    UIBezierPath *round = [UIBezierPath bezierPathWithRoundedRect:bounds cornerRadius:MIN(CGRectGetWidth(bounds), CGRectGetHeight(bounds)) * 0.11];
    [[SGRPrimary() colorWithAlphaComponent:0.04] setFill];
    [round fill];
    [[SGRSecondary() colorWithAlphaComponent:0.18] setStroke];
    round.lineWidth = 1;
    [round stroke];

    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextSaveGState(context);
    [round addClip];

    CGFloat width = CGRectGetWidth(bounds);
    CGFloat height = CGRectGetHeight(bounds);
    if (self.chrome == SGHubChromeLyrics) {
        for (NSInteger i = 0; i < 6; i++) {
            CGFloat lineWidth = width * (i == 2 ? 0.7 : 0.55);
            CGRect line = CGRectMake((width - lineWidth) / 2, height * (0.24 + i * 0.1), lineWidth, 6);
            [[SGRPrimary() colorWithAlphaComponent:i == 2 ? 0.9 : 0.25] setFill];
            [[UIBezierPath bezierPathWithRoundedRect:line cornerRadius:3] fill];
        }
    } else {
        CGFloat artSide = width * 0.62;
        CGRect art = CGRectMake((width - artSide) / 2, height * 0.16, artSide, artSide);
        [[SGRSecondary() colorWithAlphaComponent:0.16] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:art cornerRadius:8] fill];
        CGRect title = CGRectMake(width * 0.12, CGRectGetMaxY(art) + 14, width * 0.76, 8);
        [[SGRPrimary() colorWithAlphaComponent:0.8] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:title cornerRadius:4] fill];
        CGRect line = CGRectMake(width * 0.12, CGRectGetMaxY(title) + 6, width * 0.5, 6);
        [[SGRSecondary() colorWithAlphaComponent:0.4] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:line cornerRadius:3] fill];
    }

    // The progress line.
    CGFloat trackY = height - 28;
    CGRect track = CGRectMake(width * 0.1, trackY, width * 0.8, 3);
    [[SGRSecondary() colorWithAlphaComponent:0.25] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:track cornerRadius:1.5] fill];
    CGRect fill = track;
    fill.size.width *= MAX(0, MIN(1, _progress));
    [[SGRAccent() colorWithAlphaComponent:0.9] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:fill cornerRadius:1.5] fill];

    // The home indicator.
    CGRect home = CGRectMake(width * 0.35, height - 10, width * 0.3, 4);
    [[SGRPrimary() colorWithAlphaComponent:0.5] setFill];
    [[UIBezierPath bezierPathWithRoundedRect:home cornerRadius:2] fill];
    CGContextRestoreGState(context);

    _cover.frame = CGRectMake(0, height * 0.5, width, 24);
}

@end

#pragma mark - curve and bars

@implementation SGHubCurveView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _ink = SGRAccent();
    self.backgroundColor = UIColor.clearColor;
    self.contentMode = UIViewContentModeRedraw;
    return self;
}

- (void)setCurve:(NSArray<NSNumber *> *)curve { _curve = [curve copy]; [self setNeedsDisplay]; }
- (void)setInk:(UIColor *)ink { _ink = ink; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    NSArray<NSNumber *> *points = self.curve;
    if (points.count < 2 || CGRectIsEmpty(self.bounds)) return;
    CGFloat max = 0;
    for (NSNumber *number in points) max = MAX(max, number.doubleValue);
    if (max <= 0) max = 1;

    UIBezierPath *line = [UIBezierPath bezierPath];
    CGFloat step = CGRectGetWidth(self.bounds) / (points.count - 1);
    for (NSUInteger i = 0; i < points.count; i++) {
        CGFloat x = i * step;
        CGFloat y = CGRectGetHeight(self.bounds) * (1 - points[i].doubleValue / max * 0.86) - 2;
        if (i == 0) [line moveToPoint:CGPointMake(x, y)];
        else [line addCurveToPoint:CGPointMake(x, y)
                   controlPoint1:CGPointMake(x - step / 2, y)
                   controlPoint2:CGPointMake(x - step / 2, y)];
    }
    UIBezierPath *fill = [line copy];
    [fill addLineToPoint:CGPointMake(CGRectGetMaxX(self.bounds), CGRectGetMaxY(self.bounds))];
    [fill addLineToPoint:CGPointMake(0, CGRectGetMaxY(self.bounds))];
    [fill closePath];
    [[self.ink colorWithAlphaComponent:0.16] setFill];
    [fill fill];
    self.ink ? [self.ink setStroke] : nil;
    line.lineWidth = 2;
    line.lineJoinStyle = kCGLineJoinRound;
    [line stroke];
}

@end

@implementation SGHubDayBars

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _ink = SGRSecondary();
    self.backgroundColor = UIColor.clearColor;
    self.contentMode = UIViewContentModeRedraw;
    return self;
}

- (void)setDays:(NSArray<NSNumber *> *)days { _days = [days copy]; [self setNeedsDisplay]; }
- (void)setInk:(UIColor *)ink { _ink = ink; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    NSArray<NSNumber *> *days = self.days;
    if (days.count == 0 || CGRectIsEmpty(self.bounds)) return;
    CGFloat max = 1;
    for (NSNumber *number in days) max = MAX(max, number.doubleValue);
    CGFloat gap = 3;
    CGFloat bar = (CGRectGetWidth(self.bounds) - gap * (days.count - 1)) / days.count;
    for (NSUInteger i = 0; i < days.count; i++) {
        CGFloat ratio = days[i].doubleValue / max;
        CGFloat height = MAX(2, ratio * CGRectGetHeight(self.bounds));
        CGRect frame = CGRectMake(i * (bar + gap), CGRectGetHeight(self.bounds) - height, bar, height);
        [[self.ink colorWithAlphaComponent:i == days.count - 1 ? 0.95 : 0.4] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:bar / 2] fill];
    }
}

@end

@implementation SGHubBars {
    NSArray<NSString *> *_dates;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.contentMode = UIViewContentModeRedraw;
    return self;
}

- (void)setDays:(NSArray<NSNumber *> *)days {
    _days = [days copy];
    NSMutableArray<NSString *> *dates = [NSMutableArray array];
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateFormat = @"d";
    for (NSInteger i = (NSInteger)days.count - 1; i >= 0; i--) {
        [dates addObject:[formatter stringFromDate:[NSDate dateWithTimeIntervalSinceNow:-i * 86400]]];
    }
    _dates = dates;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    if (self.days.count == 0 || CGRectIsEmpty(self.bounds)) return;
    CGFloat max = 1;
    for (NSNumber *number in self.days) max = MAX(max, number.doubleValue);
    CGFloat gap = 2;
    CGFloat width = (CGRectGetWidth(self.bounds) - gap * (self.days.count - 1)) / self.days.count;
    for (NSUInteger i = 0; i < self.days.count; i++) {
        CGFloat height = MAX(2, self.days[i].doubleValue / max * (CGRectGetHeight(self.bounds) - 14));
        CGRect frame = CGRectMake(i * (width + gap), CGRectGetHeight(self.bounds) - 14 - height, width, height);
        [[SGRAccent() colorWithAlphaComponent:0.45] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:width / 2] fill];
        if (i % 7 == 0) {
            NSDictionary *attributes = @{ NSFontAttributeName: [UIFont systemFontOfSize:8], NSForegroundColorAttributeName: SGRTertiary() };
            [_dates[i] drawAtPoint:CGPointMake(i * (width + gap), CGRectGetHeight(self.bounds) - 11) withAttributes:attributes];
        }
    }
}

@end

#pragma mark - the phone's screen

@implementation SGHubLiveScreen {
    SGHubChromeView *_chrome;
}

- (instancetype)initWithItem:(SGHubItem *)item size:(CGSize)size {
    self = [super initWithFrame:CGRectMake(0, 0, size.width, size.height)];
    if (!self) return nil;
    self.backgroundColor = UIColor.blackColor;
    self.layer.cornerRadius = MIN(size.width, size.height) * 0.1;
    self.clipsToBounds = YES;

    _chrome = [[SGHubChromeView alloc] initWithChrome:item.kind == SGHubKindLyrics ? SGHubChromeLyrics : SGHubChromePlayer];
    _chrome.frame = self.bounds;
    _chrome.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_chrome];
    [_chrome drawPlayer:0.42];

    UILabel *name = sgHubLabel(item.name, SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    name.textAlignment = NSTextAlignmentCenter;
    name.frame = CGRectMake(8, size.height - 52, size.width - 16, 16);
    [self addSubview:name];
    _still = _chrome;
    return self;
}

- (void)setLive:(UIView *)live {
    [_live removeFromSuperview];
    _live = live;
    if (!live) return;
    live.frame = self.bounds;
    live.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:live];
    _still.alpha = 0.0001;
}

@end

#pragma mark - release card

@implementation SGHubReleaseCard {
    UIImageView *_icon;
    UIImageView *_chevron;
    UILabel *_title;
    UILabel *_word;
    NSString *_date;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = sgHubCardFill();
    self.layer.cornerRadius = SGRRadiusCard;
    _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"shippingbox.fill"]];
    _icon.tintColor = SGRAccent();
    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
    _chevron.tintColor = SGRTertiary();
    _title = sgHubLabel(nil, SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _word = sgHubLabel(nil, SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    [self addSubview:_icon];
    [self addSubview:_title];
    [self addSubview:_word];
    [self addSubview:_chevron];
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(open)];
    [self addGestureRecognizer:tap];
    self.userInteractionEnabled = YES;
    [self update];
    return self;
}

- (void)setNewest:(NSString *)newest { _newest = [newest copy]; [self update]; }
- (void)setOpenNotes:(void (^)(void))openNotes { _openNotes = [openNotes copy]; }

- (void)update {
    _title.text = self.newest.length ? [NSString stringWithFormat:@"Spour %@", self.newest] : @"Release notes";
    _word.text = @"What changed, and what to do about it";
    _date = self.newest;
    [self setNeedsLayout];
}

- (NSString *)statusAt:(NSTimeInterval)now {
    return self.newest.length ? @"The latest release" : @"Nothing released yet";
}

- (void)open { if (self.openNotes) self.openNotes(); }

- (CGFloat)heightForWidth:(CGFloat)width { return 64; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = 24;
    _icon.frame = CGRectMake(SGRGrid * 2, (CGRectGetHeight(self.bounds) - side) / 2, side, side);
    _chevron.frame = CGRectMake(CGRectGetWidth(self.bounds) - SGRGrid * 2 - 12, (CGRectGetHeight(self.bounds) - 16) / 2, 12, 16);
    CGFloat textX = CGRectGetMaxX(_icon.frame) + SGRGrid * 1.5;
    CGFloat textWidth = CGRectGetMinX(_chevron.frame) - textX - SGRGrid;
    _title.frame = CGRectMake(textX, 14, textWidth, 20);
    _word.frame = CGRectMake(textX, 34, textWidth, 16);
}

@end

#pragma mark - news

@implementation SGHubNewsView {
    UIScrollView *_scroll;
    UIPageControl *_dots;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _scroll = [UIScrollView new];
    _scroll.showsHorizontalScrollIndicator = NO;
    _scroll.pagingEnabled = YES;
    _scroll.delegate = (id<UIScrollViewDelegate>)self;
    _dots = [UIPageControl new];
    _dots.currentPageIndicatorTintColor = SGRPrimary();
    _dots.pageIndicatorTintColor = [SGRPrimary() colorWithAlphaComponent:0.25];
    _dots.userInteractionEnabled = NO;
    [self addSubview:_scroll];
    [self addSubview:_dots];
    return self;
}

- (void)setItems:(NSArray<SGNewsItem *> *)items {
    _items = [items copy];
    for (UIView *view in _scroll.subviews) [view removeFromSuperview];
    CGFloat width = CGRectGetWidth(self.bounds) - self.inset * 2;
    CGFloat height = MAX(0, CGRectGetHeight(self.bounds) - 22);
    NSUInteger index = 0;
    for (SGNewsItem *item in _items) {
        SGHubNotice *notice = [[SGHubNotice alloc] initWithItem:item];
        notice.frame = CGRectMake(self.inset + index * (width + SGRGrid), 0, width, height);
        [_scroll addSubview:notice];
        index++;
    }
    _scroll.contentSize = CGSizeMake(self.inset * 2 + index * (width + SGRGrid) - SGRGrid, height);
    _dots.numberOfPages = MAX(1, _items.count);
    [self setNeedsLayout];
}

- (void)setInset:(CGFloat)inset { _inset = inset; [self setNeedsLayout]; [self setItems:_items]; }

- (CGFloat)heightForWidth:(CGFloat)width { return 132; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = CGRectGetHeight(self.bounds) - 22;
    _scroll.frame = CGRectMake(0, 0, CGRectGetWidth(self.bounds), height);
    _dots.frame = CGRectMake(0, height + 2, CGRectGetWidth(self.bounds), 18);
}

- (void)markShown {
    [NSUserDefaults.standardUserDefaults setObject:[NSDate date] forKey:SGHubKeyNewsSeen];
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    CGFloat width = MAX(1, scrollView.bounds.size.width);
    _dots.currentPage = MAX(0, (NSInteger)round(scrollView.contentOffset.x / width));
}

@end

#pragma mark - trend row

@implementation SGHubTrendRow {
    UILabel *_rank;
    UILabel *_name;
    UILabel *_byline;
    UIView *_trend;
    UIView *_bars;
    UIView *_thumb;
    UIView *_control;
    UIView *_rule;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _rank = sgHubLabel(nil, SGRFont(UIFontTextStyleFootnote, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge), SGRTertiary());
    _name = sgHubLabel(nil, SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _name.numberOfLines = 1;
    _byline = sgHubLabel(nil, SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    _byline.numberOfLines = 1;
    _trend = [UIView new];
    _trend.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.9];
    _trend.layer.cornerRadius = 1;
    _bars = [SGHubDayBars new];
    _thumb = [UIView new];
    _thumb.backgroundColor = [SGRSecondary() colorWithAlphaComponent:0.2];
    _thumb.layer.cornerRadius = 8;
    _thumb.layer.masksToBounds = YES;
    _control = [UIView new];
    _rule = [UIView new];
    _rule.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.12];
    for (UIView *view in @[ _thumb, _rank, _name, _byline, _trend, _bars, _control, _rule ]) [self addSubview:view];
    return self;
}

- (void)setItem:(SGHubItem *)item {
    _item = item;
    _name.text = item.name;
    _byline.text = [NSString stringWithFormat:@"%@ · %ld hearts", item.author, (long)item.hearts];
    ((SGHubDayBars *)_bars).days = @[ @(item.before), @(item.before + item.week / 3),
                   @(item.before + item.week / 2), @(item.week) ];
    ((SGHubDayBars *)_bars).ink = [SGRSecondary() colorWithAlphaComponent:0.7];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@ by %@", item.name, item.author];
}

- (UILabel *)rank { return _rank; }
- (UILabel *)name { return _name; }
- (UILabel *)byline { return _byline; }
- (UIView *)trend { return _trend; }
- (UIView *)bars { return _bars; }
- (UIView *)thumb { return _thumb; }
- (UIView *)control { return _control; }
- (UIView *)rule { return _rule; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    _rank.frame = CGRectMake(0, 10, 22, 20);
    _thumb.frame = CGRectMake(28, 8, 44, 44);
    _name.frame = CGRectMake(84, 10, width - 84 - 70, 20);
    _byline.frame = CGRectMake(84, 32, width - 84 - 70, 16);
    _bars.frame = CGRectMake(width - 62, 14, 54, 32);
    _trend.frame = CGRectMake(width - 62, 50, MAX(0, MIN(54, 54 * (self.item.week / MAX(1.0, self.item.before + self.item.week)))), 2);
    _rule.frame = CGRectMake(84, height - 0.5, width - 84, 0.5);
}

@end

#pragma mark - cells

@implementation SGHubPairCell {
    UILabel *_label;
    UILabel *_value;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _label = sgHubLabel(nil, SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    _value = sgHubLabel(nil, SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _value.textAlignment = NSTextAlignmentRight;
    [self.contentView addSubview:_label];
    [self.contentView addSubview:_value];
    return self;
}

- (UILabel *)label { return _label; }
- (UILabel *)value { return _value; }

+ (CGFloat)split:(CGFloat)width { return MAX(110, MIN(width * 0.36, 180)); }

+ (CGFloat)heightFor:(NSString *)value label:(NSString *)label width:(CGFloat)width {
    CGFloat split = [self split:width];
    CGSize a = [label boundingRectWithSize:CGSizeMake(split - 8, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                               attributes:@{ NSFontAttributeName: [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline] } context:nil].size;
    CGSize b = [value boundingRectWithSize:CGSizeMake(width - split - SGRGrid * 2, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                               attributes:@{ NSFontAttributeName: [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline] } context:nil].size;
    return MAX(44, MAX(a.height, b.height) + 20);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.contentView.bounds);
    CGFloat split = [SGHubPairCell split:width];
    _label.frame = CGRectMake(SGRGrid, 10, split - 8, CGRectGetHeight(self.bounds) - 20);
    _value.frame = CGRectMake(split + 8, 10, width - split - SGRGrid * 2, CGRectGetHeight(self.bounds) - 20);
    _label.numberOfLines = 0;
    _value.numberOfLines = 0;
}

@end

@implementation SGHubViewCell

+ (Class)layerClass { return CATransformLayer.class; }

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    self = [super initWithStyle:style reuseIdentifier:identifier];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    _wide = YES;
    return self;
}

- (void)setHeld:(UIView *)held {
    [_held removeFromSuperview];
    _held = held;
    if (held) [self.contentView addSubview:held];
    [self setNeedsLayout];
}

- (void)setWide:(BOOL)wide { _wide = wide; [self setNeedsLayout]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat inset = self.wide ? 0 : SGRGrid;
    self.held.frame = CGRectInset(CGRectMake(0, 0, CGRectGetWidth(self.contentView.bounds), CGRectGetHeight(self.contentView.bounds)), inset, 4);
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return [self.held hitTest:point withEvent:event] != nil;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return [self.held hitTest:point withEvent:event];
}

@end

#pragma mark - person card

@implementation SGHubPersonCard {
    UILabel *_letter;
    UILabel *_name;
    UILabel *_count;
}

- (instancetype)initWithPerson:(SGHubPerson *)person locked:(BOOL)locked {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    self.backgroundColor = sgHubCardFill();
    self.layer.cornerRadius = SGRRadiusCard;
    _letter = sgHubLabel(nil, [UIFont systemFontOfSize:22 weight:UIFontWeightSemibold], SGRPrimary());
    _letter.textAlignment = NSTextAlignmentCenter;
    _letter.layer.cornerRadius = 22;
    _letter.layer.masksToBounds = YES;
    _letter.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.25];
    _name = sgHubLabel(nil, SGRFont(UIFontTextStyleFootnote, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _name.textAlignment = NSTextAlignmentCenter;
    _name.numberOfLines = 1;
    _count = sgHubLabel(nil, SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    _count.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_letter];
    [self addSubview:_name];
    [self addSubview:_count];
    self.person = person;
    self.userInteractionEnabled = !locked;
    self.alpha = locked ? 0.5 : 1;
    return self;
}

- (void)setPerson:(SGHubPerson *)person {
    _person = person;
    NSString *initial = person.name.length ? [person.name substringToIndex:1] : (person.handle.length ? [person.handle substringToIndex:1].uppercaseString : @"?");
    _letter.text = initial;
    _name.text = person.name ?: person.handle;
    _count.text = [NSString stringWithFormat:@"%ld · %ld hearts", (long)person.items, (long)person.hearts];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    _letter.frame = CGRectMake((width - 44) / 2, 12, 44, 44);
    _name.frame = CGRectMake(6, 62, width - 12, 16);
    _count.frame = CGRectMake(6, 80, width - 12, 14);
}

@end
