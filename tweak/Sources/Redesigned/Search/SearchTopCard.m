// Search redesign: the top result as one card. The picture sits at the trailing edge, the title and
// subtitle at the leading one, and the card takes its colour from the picture: a dark fill, a gradient
// shade and a lit rim, the way the artwork's own colour reads under the glass. The disc at the corner
// plays the result.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

static UIColor *colourOf(UIImage *image) {
    CGImageRef bitmap = image.CGImage;
    if (!bitmap) return nil;
    unsigned char pixel[4] = {0, 0, 0, 255};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!context) return nil;
    CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), bitmap);
    CGContextRelease(context);
    return [UIColor colorWithRed:pixel[0] / 255.0 green:pixel[1] / 255.0 blue:pixel[2] / 255.0 alpha:1];
}

static UIColor *darkened(UIColor *colour) {
    CGFloat hue = 0, saturation = 0, brightness = 0, alpha = 1;
    if (![colour getHue:&hue saturation:&saturation brightness:&brightness alpha:&alpha]) return SGRNeutralField();
    return [UIColor colorWithHue:hue saturation:MIN(0.75, saturation) brightness:0.16 alpha:1];
}

@interface SGRTopCard ()
@property (nonatomic, strong) UIView *fill;
@property (nonatomic, strong) CAGradientLayer *shade;
@property (nonatomic, strong) CALayer *lit;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *subtitle;
@property (nonatomic, strong) UIImageView *glyph;
@property (nonatomic, strong) UIColor *shown;
@property (nonatomic, strong) UIColor *ink;
@property (nonatomic, copy) NSString *titleText;
@property (nonatomic, copy) NSString *typed;
@property (nonatomic, copy) NSString *subtitleText;
@property (nonatomic) NSInteger kind;
@end

@implementation SGRTopCard

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.clipsToBounds = YES;
    self.layer.cornerRadius = SGRRadiusCard;
    self.layer.cornerCurve = kCACornerCurveContinuous;

    _fill = [UIView new];
    _fill.userInteractionEnabled = NO;
    _fill.layer.cornerRadius = SGRRadiusCard;
    _fill.layer.cornerCurve = kCACornerCurveContinuous;
    _fill.clipsToBounds = YES;
    [self addSubview:_fill];

    _shade = [CAGradientLayer layer];
    _shade.startPoint = CGPointMake(0, 0);
    _shade.endPoint = CGPointMake(1, 1);
    [_fill.layer addSublayer:_shade];

    _lit = [CALayer layer];
    _lit.cornerRadius = SGRRadiusCard;
    _lit.cornerCurve = kCACornerCurveContinuous;
    _lit.borderWidth = 1;
    [_fill.layer addSublayer:_lit];

    _title = [UILabel new];
    _title.textColor = SGRPrimary();
    _title.numberOfLines = 2;
    [self addSubview:_title];

    _subtitle = [UILabel new];
    _subtitle.textColor = SGRSecondary();
    _subtitle.numberOfLines = 1;
    [self addSubview:_subtitle];

    _glyph = [UIImageView new];
    _glyph.contentMode = UIViewContentModeScaleAspectFit;
    _glyph.tintColor = SGRPrimary();
    [self addSubview:_glyph];

    _picture = [UIImageView new];
    _picture.contentMode = UIViewContentModeScaleAspectFill;
    _picture.clipsToBounds = YES;
    _picture.layer.cornerRadius = SGRRadiusCover;
    _picture.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_picture];

    _disc = [UIButton buttonWithType:UIButtonTypeCustom];
    _disc.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
    _disc.layer.cornerRadius = 22;
    _disc.layer.cornerCurve = kCACornerCurveContinuous;
    _disc.tintColor = SGRPrimary();
    UIImageView *play = [UIImageView new];
    play.tag = 1;
    play.tintColor = SGRPrimary();
    play.contentMode = UIViewContentModeScaleAspectFit;
    if (@available(iOS 13.0, *)) {
        play.image = [UIImage systemImageNamed:@"play.fill"];
    }
    [_disc addSubview:play];
    [self addSubview:_disc];

    _ink = SGRPrimary();
    _shown = nil;
    [self refreshColorAnimated:NO];
    return self;
}

- (void)dealloc {
    [_disc removeTarget:self action:NULL forControlEvents:UIControlEventAllEvents];
}

- (void)hostDown {
    [self setHighlighted:YES];
}

- (void)hostUp {
    [self setHighlighted:NO];
}

- (void)followControl:(UIControl *)control {
    [control addTarget:self action:@selector(hostDown) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [control addTarget:self action:@selector(hostUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
}

- (void)unfollowControl:(UIControl *)control {
    [control removeTarget:self action:@selector(hostDown) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [control removeTarget:self action:@selector(hostUp) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    SGRAnimate(SGRMotionPress, ^{
        self.transform = highlighted ? CGAffineTransformMakeScale(0.98, 0.98) : CGAffineTransformIdentity;
    }, nil);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    self.fill.frame = bounds;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    self.shade.frame = self.fill.bounds;
    self.lit.frame = self.fill.bounds;
    [CATransaction commit];

    CGFloat inset = SGRSideMargin;
    CGFloat pictureSide = MIN(88, bounds.size.height - inset * 2);
    self.picture.frame = CGRectMake(CGRectGetMaxX(bounds) - inset - pictureSide, round(CGRectGetMidY(bounds) - pictureSide / 2), pictureSide, pictureSide);

    CGFloat discSide = 44;
    self.disc.frame = CGRectMake(CGRectGetMinX(self.picture.frame), CGRectGetMaxY(self.picture.frame) - discSide / 2, discSide, discSide);
    UIImageView *play = [self.disc viewWithTag:1];
    play.frame = CGRectInset(self.disc.bounds, 13, 13);

    CGFloat textWidth = MAX(0, CGRectGetMinX(self.picture.frame) - inset * 2 - SGRGrid);
    self.glyph.frame = CGRectMake(inset, inset, 18, 18);
    self.title.frame = CGRectMake(inset, CGRectGetMaxY(self.glyph.frame) + SGRGrid, textWidth, 44);
    self.subtitle.frame = CGRectMake(inset, CGRectGetMaxY(self.title.frame) + 2, textWidth, 18);
}

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle typed:(NSString *)typed kind:(NSInteger)kind image:(UIImage *)image {
    self.titleText = title;
    self.subtitleText = subtitle;
    self.typed = typed;
    self.kind = kind;
    self.picture.image = image;
    self.glyph.image = nil;
    if (@available(iOS 13.0, *)) {
        self.glyph.image = [UIImage systemImageNamed:kind == 0 ? @"music.note" : kind == 1 ? @"person.fill" : kind == 2 ? @"rectangle.stack.fill" : @"magnifyingglass"];
    }
    [self styleTitle];
    [self refreshColorAnimated:YES];
    [self setNeedsLayout];
}

- (void)styleTitle {
    UIFont *titleFont = SGRFont(UIFontTextStyleTitle3, UIFontWeightBold, UIContentSizeCategoryLarge);
    UIFont *subtitleFont = SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryLarge);
    if (self.typed.length && self.titleText.length) {
        NSMutableAttributedString *text = [[NSMutableAttributedString alloc] initWithString:self.titleText];
        [text addAttribute:NSForegroundColorAttributeName value:self.ink range:NSMakeRange(0, self.titleText.length)];
        [text addAttribute:NSFontAttributeName value:titleFont range:NSMakeRange(0, self.titleText.length)];
        NSRange typedRange = [self.titleText rangeOfString:self.typed options:NSCaseInsensitiveSearch];
        if (typedRange.location != NSNotFound) [text addAttribute:NSForegroundColorAttributeName value:SGRAccent() range:typedRange];
        self.title.attributedText = text;
    } else {
        self.title.text = self.titleText;
        self.title.font = titleFont;
        self.title.textColor = self.ink;
    }
    self.subtitle.text = self.subtitleText;
    self.subtitle.font = subtitleFont;
}

- (void)refreshColor {
    [self refreshColorAnimated:NO];
}

- (void)refreshColorAnimated:(BOOL)animated {
    UIColor *colour = self.picture.image ? colourOf(self.picture.image) : nil;
    UIColor *fill = colour ? darkened(colour) : SGRNeutralField();
    if (self.shown && CGColorEqualToColor(self.shown.CGColor, fill.CGColor)) return;
    self.shown = fill;
    void (^paint)(void) = ^{
        self.fill.backgroundColor = fill;
        self.shade.colors = @[(id)[fill colorWithAlphaComponent:0].CGColor, (id)[[UIColor blackColor] colorWithAlphaComponent:0.45].CGColor];
        self.lit.borderColor = [(colour ?: [UIColor whiteColor]) colorWithAlphaComponent:0.22].CGColor;
        self.ink = SGRPrimary();
        [self styleTitle];
    };
    if (animated && !SGRReduceMotion()) {
        [UIView animateWithDuration:SGRCrossfade animations:paint];
    } else {
        paint();
    }
}

@end
