// Artist redesign: the small artist page at the top of the Artists page of Mod Settings, so a switch
// can be seen without leaving the settings. Chroma's SGRArtistPreviewCard builds on the Kit's
// SGRSettingsPreview; spour's Kit has no such base (its settings pages draw their previews
// themselves), so the card here is a plain UIView with the same job: one small artist page, its
// parts switched on and off, redrawn whenever a switch on the page changes.
//
// It shows only what the real page does: the name and the listeners (or not, listenersInAbout), the
// Music / Video / Merch strip (or not, hideTabs), the sections the list drops, and the liked chip in
// the chosen style. It takes no touches.
//
// Threading: main thread only.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Artist.h"

static const CGFloat kHeight = 214, kPad = 16, kPortrait = 56, kLine = 15, kLineGap = 6;

@implementation SGRArtistPreviewCard {
    CAGradientLayer *_wash;
    UIView *_portrait, *_tabs;
    UILabel *_letter, *_name, *_listeners;
    SGRArtistLikedDecor *_liked;
    NSMutableArray<UILabel *> *_lines;
}

+ (CGFloat)wantedHeight {
    return kHeight;
}

- (UILabel *)label:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = SGRNeutralField();
    self.clipsToBounds = YES;
    self.layer.cornerRadius = SGRRadiusCard;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.userInteractionEnabled = NO;
    self.isAccessibilityElement = NO;
    self.accessibilityElementsHidden = YES;

    _wash = [CAGradientLayer layer];
    _wash.colors = @[(id)[SGRAccent() colorWithAlphaComponent:0.55].CGColor,
                     (id)[SGRNeutralField() colorWithAlphaComponent:0].CGColor];
    _wash.startPoint = CGPointMake(0, 0);
    _wash.endPoint = CGPointMake(1, 1);
    [self.layer addSublayer:_wash];

    _portrait = [UIView new];
    _portrait.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.18];
    _portrait.layer.cornerRadius = kPortrait / 2;
    [self addSubview:_portrait];

    _letter = [self label:@"A" font:SGRFont(UIFontTextStyleTitle1, UIFontWeightBold, UIContentSizeCategoryLarge) color:SGRPrimary()];
    _letter.textAlignment = NSTextAlignmentCenter;
    [_portrait addSubview:_letter];

    _name = [self label:@"Artist" font:SGRFont(UIFontTextStyleTitle2, UIFontWeightBold, UIContentSizeCategoryExtraLarge) color:SGRPrimary()];
    [self addSubview:_name];

    _listeners = [self label:@"1.2M monthly listeners" font:SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryLarge) color:SGRSecondary()];
    [self addSubview:_listeners];

    _liked = [SGRArtistLikedDecor new];
    [self addSubview:_liked];

    _tabs = [UIView new];
    _tabs.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.12];
    _tabs.layer.cornerRadius = 8;
    [self addSubview:_tabs];
    UILabel *tabs = [self label:@"Music     Video     Merch" font:SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryLarge) color:SGRSecondary()];
    tabs.tag = 1;
    [_tabs addSubview:tabs];

    _lines = [NSMutableArray array];
    for (NSString *title in @[@"Popular", @"Artist pick", @"Release countdown", @"Music videos", @"About"]) {
        UILabel *line = [self label:title font:SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryLarge) color:SGRPrimary()];
        [self addSubview:line];
        [_lines addObject:line];
    }
    [self conditionsChanged];
    return self;
}

// Three small covers for the chip, drawn once: the preview has no artwork of its own.
static NSArray<UIImage *> *sampleCovers(void) {
    static NSArray<UIImage *> *covers;
    if (covers) return covers;
    NSArray<UIColor *> *colors = @[[SGRAccent() colorWithAlphaComponent:0.9], UIColor.systemPinkColor, UIColor.systemOrangeColor];
    NSMutableArray *made = [NSMutableArray array];
    for (UIColor *color in colors) {
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(40, 40)];
        UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [color setFill];
            [context fillRect:CGRectMake(0, 0, 40, 40)];
        }];
        [made addObject:image];
    }
    covers = made;
    return covers;
}

- (void)conditionsChanged {
    _listeners.alpha = SGFlag(SGRKeyArtistListenersInAbout, NO) ? 0 : 1;
    _tabs.alpha = SGFlag(SGRKeyArtistHideTabs, YES) ? 0 : 1;

    // Popular always stays; the rest dim where the page drops them, so the card keeps its shape.
    NSArray<NSString *> *keys = @[@"", SGRKeyArtistHidePick, SGRKeyArtistHideCountdown, SGRKeyArtistHideVideos, SGRKeyArtistHideAbout];
    NSArray<NSNumber *> *defaults = @[@NO, @NO, @NO, @YES, @NO];
    [_lines enumerateObjectsUsingBlock:^(UILabel *line, NSUInteger index, BOOL *stop) {
        NSString *key = keys[index];
        BOOL off = key.length ? SGFlag(key, defaults[index].boolValue) : NO;
        line.alpha = off ? 0.28 : 1;
    }];

    NSInteger style = SGInt(SGRKeyArtistLikedStyle, 1);
    _liked.showsCovers = style >= 1;
    _liked.showsChevron = style >= 2;
    [_liked showCount:128 covers:sampleCovers()];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _wash.frame = bounds;
    [CATransaction commit];

    _portrait.frame = CGRectMake(kPad, kPad, kPortrait, kPortrait);
    _letter.frame = _portrait.bounds;
    CGFloat textX = kPad + kPortrait + 12;
    _name.frame = CGRectMake(textX, 19, bounds.size.width - textX - kPad, 28);
    _listeners.frame = CGRectMake(textX, 47, bounds.size.width - textX - kPad, 17);

    CGFloat chipWidth = [_liked wantedWidth];
    _liked.frame = CGRectMake(bounds.size.width - kPad - chipWidth, 82, chipWidth, 22);

    _tabs.frame = CGRectMake(kPad, 78, 196, 24);
    _tabs.subviews.firstObject.frame = CGRectInset(_tabs.bounds, 10, 0);

    CGFloat y = 112;
    for (UILabel *line in _lines) {
        line.frame = CGRectMake(kPad, y, bounds.size.width - kPad * 2, kLine);
        y += kLine + kLineGap;
    }
}

@end
