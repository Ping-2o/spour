#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "HomeKeys.h"
#import "HomeHero.h"
#import "HomePreview.h"

#pragma mark - base

@interface SGRHomePreviewBase ()
@property (nonatomic, strong) UILabel *header;
@end

@implementation SGRHomePreviewBase

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = SGRElevated(SGRNeutralField());
    self.layer.cornerRadius = SGRRadiusCard;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;

    _header = [UILabel new];
    _header.textColor = SGRSecondary();
    _header.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    [self addSubview:_header];

    _feed = [UIView new];
    [self addSubview:_feed];
    return self;
}

- (void)show:(NSString *)name {
    self.header.text = [name uppercaseString];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width - SGRSideMargin * 2;
    self.header.frame = CGRectMake(SGRSideMargin, SGRSideMargin, width, ceil(self.header.font.lineHeight));
    self.feed.frame = CGRectMake(SGRSideMargin, CGRectGetMaxY(self.header.frame) + SGRGrid, width, CGRectGetHeight(self.bounds) - CGRectGetMaxY(self.header.frame) - SGRGrid);
}

@end

#pragma mark - ambient card

@interface SGRHomeAmbientCardView ()
@property (nonatomic, strong) CAGradientLayer *wash;
@property (nonatomic, strong) UILabel *line;
@property (nonatomic, strong) UILabel *caption;
@property (nonatomic, strong) UIImageView *play;
@property (nonatomic) BOOL playing;
@end

@implementation SGRHomeAmbientCardView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.layer.cornerRadius = SGRRadiusCard;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;

    _wash = [CAGradientLayer layer];
    _wash.colors = @[(id)[UIColor colorWithRed:0.16 green:0.22 blue:0.52 alpha:1].CGColor,
                     (id)[UIColor colorWithRed:0.06 green:0.24 blue:0.30 alpha:1].CGColor];
    _wash.startPoint = CGPointMake(0, 0);
    _wash.endPoint = CGPointMake(1, 1);
    [self.layer addSublayer:_wash];

    _line = [UILabel new];
    _line.text = @"Ambient";
    _line.textColor = SGRPrimary();
    _line.font = SGRFont(UIFontTextStyleHeadline, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    [self addSubview:_line];

    _caption = [UILabel new];
    _caption.text = @"Focus";
    _caption.textColor = SGRSecondary();
    _caption.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryLarge);
    [self addSubview:_caption];

    _play = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"play.fill"]];
    _play.tintColor = SGRPrimary();
    _play.contentMode = UIViewContentModeCenter;
    _play.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _play.layer.cornerRadius = 16;
    _play.clipsToBounds = YES;
    [self addSubview:_play];

    [self addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];
    [self refresh];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.wash.frame = self.bounds;
    [CATransaction commit];
    CGFloat width = self.bounds.size.width;
    self.line.frame = CGRectMake(SGRSideMargin, SGRSideMargin, width - SGRSideMargin * 3 - 32, ceil(self.line.font.lineHeight));
    self.caption.frame = CGRectMake(SGRSideMargin, CGRectGetMaxY(self.line.frame) + 2, CGRectGetWidth(self.line.frame), ceil(self.caption.font.lineHeight));
    self.play.frame = CGRectMake(width - SGRSideMargin - 32, self.bounds.size.height - SGRSideMargin - 32, 32, 32);
}

- (void)refresh {
    BOOL shown = SGFlag(@"spotifyglass.ambient.homeCard", NO);
    self.hidden = !shown;
    self.playing = NO;
    self.play.image = [UIImage systemImageNamed:@"play.fill"];
}

- (void)playTapped {
    self.playing = !self.playing;
    self.play.image = [UIImage systemImageNamed:self.playing ? @"pause.fill" : @"play.fill"];
    if (self.opened) self.opened();
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.8 : 1;
}

@end

#pragma mark - preview card

@interface SGRHomePreviewCard ()
@property (nonatomic) CGFloat contentHeight;
@end

@implementation SGRHomePreviewCard

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    [self show:@"Home"];
    return self;
}

static UILabel *partLabel(NSString *text, UIFontTextStyle style, UIFontWeight weight) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.textColor = SGRPrimary();
    label.font = SGRFont(style, weight, UIContentSizeCategoryLarge);
    return label;
}

static char kPlateGlassKey;

// A shelf plate on the same glass a shortcut tile uses when "Shortcuts in Liquid Glass" is on: the
// cover colour washes over the shared material rather than replacing it.
static void dressPlate(UIView *view, UIColor *color) {
    if (!SGFlag(SGRHomeGlassShortcuts, NO)) return;
    UIView *glass = SGRGlassRoundedInside(view, &kPlateGlassKey, view.bounds.size, SGRRadiusCover);
    UIColor *tint = [color colorWithAlphaComponent:0.38];
    if ([glass isKindOfClass:UIVisualEffectView.class]) ((UIVisualEffectView *)glass).contentView.backgroundColor = tint;
    else glass.backgroundColor = tint;
}

static UIView *plate(CGFloat width, CGFloat height, UIColor *color, NSString *text) {
    UIView *view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, height)];
    view.backgroundColor = color;
    view.layer.cornerRadius = SGRRadiusCover;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    if (text.length) {
        UILabel *label = partLabel(text, UIFontTextStyleCaption1, UIFontWeightSemibold);
        label.frame = CGRectMake(6, height - 18, width - 12, 14);
        label.textColor = SGRPrimary();
        label.lineBreakMode = NSLineBreakByTruncatingTail;
        [view addSubview:label];
    }
    dressPlate(view, color);
    return view;
}

- (CGFloat)heading:(NSString *)text at:(CGFloat)y width:(CGFloat)width {
    UILabel *label = partLabel(text, UIFontTextStyleSubheadline, UIFontWeightSemibold);
    label.frame = CGRectMake(0, y, width, ceil(label.font.lineHeight));
    [self.feed addSubview:label];
    return CGRectGetMaxY(label.frame) + SGRGrid;
}

- (CGFloat)shelf:(NSString *)title at:(CGFloat)y width:(CGFloat)width colors:(NSArray<UIColor *> *)colors height:(CGFloat)height {
    y = [self heading:title at:y width:width];
    CGFloat gap = SGRGrid;
    CGFloat card = (width - gap * (colors.count - 1)) / MAX(1, colors.count);
    [colors enumerateObjectsUsingBlock:^(UIColor *color, NSUInteger index, BOOL *stop) {
        UIView *view = plate(card, height, color, nil);
        view.frame = CGRectMake(index * (card + gap), y, card, height);
        [self.feed addSubview:view];
    }];
    return y + height + SGRGrid * 2;
}

- (void)layoutFeed:(BOOL)animated {
    for (UIView *view in self.feed.subviews) [view removeFromSuperview];
    CGFloat width = MAX(200, self.bounds.size.width - SGRSideMargin * 2);
    CGFloat y = 0;

    if ([SGRHomeHero enabled]) {
        y = [self shelf:@"Top picks" at:y width:width colors:@[[UIColor colorWithRed:0.38 green:0.20 blue:0.46 alpha:1],
                                                              [UIColor colorWithRed:0.14 green:0.32 blue:0.44 alpha:1],
                                                              [UIColor colorWithRed:0.42 green:0.26 blue:0.16 alpha:1]] height:110];
    }
    if (!SGFlag(SGRHomeHideShortcuts, NO)) {
        y = [self shelf:@"Shortcuts" at:y width:width colors:@[[UIColor colorWithRed:0.20 green:0.36 blue:0.28 alpha:1],
                                                               [UIColor colorWithRed:0.36 green:0.22 blue:0.22 alpha:1],
                                                               [UIColor colorWithRed:0.22 green:0.26 blue:0.40 alpha:1],
                                                               [UIColor colorWithRed:0.34 green:0.30 blue:0.18 alpha:1]] height:56];
    }
    if (!SGFlag(SGRHomeHideDJ, NO)) {
        y = [self shelf:@"Your DJ" at:y width:width colors:@[[UIColor colorWithRed:0.22 green:0.18 blue:0.38 alpha:1]] height:76];
    }
    if (SGFlag(SGRHomeShowPreviews, NO)) {
        y = [self shelf:@"Video previews" at:y width:width colors:@[[UIColor colorWithRed:0.16 green:0.28 blue:0.32 alpha:1]] height:88];
    }
    if (SGFlag(SGRHomeShowSuggestions, NO)) {
        y = [self shelf:@"Suggestions" at:y width:width colors:@[[UIColor colorWithRed:0.28 green:0.22 blue:0.34 alpha:1],
                                                                   [UIColor colorWithRed:0.16 green:0.30 blue:0.30 alpha:1]] height:78];
    }
    y = [self shelf:@"Jump back in" at:y width:width colors:@[[UIColor colorWithRed:0.30 green:0.20 blue:0.24 alpha:1],
                                                              [UIColor colorWithRed:0.18 green:0.30 blue:0.34 alpha:1],
                                                              [UIColor colorWithRed:0.32 green:0.26 blue:0.18 alpha:1]] height:78];
    y = [self shelf:@"Recents" at:y width:width colors:@[[UIColor colorWithRed:0.24 green:0.24 blue:0.34 alpha:1],
                                                          [UIColor colorWithRed:0.34 green:0.20 blue:0.30 alpha:1],
                                                          [UIColor colorWithRed:0.18 green:0.32 blue:0.26 alpha:1]] height:78];

    if (SGFlag(@"spotifyglass.ambient.homeCard", NO)) {
        SGRHomeAmbientCardView *ambient = [[SGRHomeAmbientCardView alloc] initWithFrame:CGRectMake(0, y, width, 96)];
        [self.feed addSubview:ambient];
        y += 96 + SGRGrid * 2;
    }

    self.contentHeight = y;
    [self setNeedsLayout];
    if (animated) SGRAnimate(SGRMotionLayout, ^{ [self layoutIfNeeded]; }, nil);
}

+ (CGFloat)heightForWidth:(CGFloat)width {
    SGRHomePreviewCard *card = [[SGRHomePreviewCard alloc] initWithFrame:CGRectMake(0, 0, width, 10)];
    [card layoutFeed:NO];
    return SGRSideMargin + 22 + SGRGrid + card.contentHeight + SGRSideMargin;
}

@end
