#import "SGPreviewPlay.h"
#import "SGPageStyle.h"
#import "Core/SGGlass.h"

@implementation SGRSettingsPreviewPlay {
    UIImageView *_glyph;
    UILabel *_word;
    UIVisualEffectView *_glassView;
    UIColor *_askedTint, *_askedFill, *_askedContent, *_fill, *_glassTint;
    BOOL _askedGlass, _glass;
    NSInteger _playLook;
    UIColor *_pageAccent;
    BOOL _glyphOnly, _rounded;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.backgroundColor = UIColor.whiteColor;
    self.layer.cornerRadius = frame.size.height / 2;
    self.layer.cornerCurve = kCACornerCurveContinuous;

    _glyph = [[UIImageView alloc] initWithImage:[self playImage]];
    _glyph.contentMode = UIViewContentModeCenter;
    [self addSubview:_glyph];

    _word = [UILabel new];
    _word.text = @"Play";
    _word.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [self addSubview:_word];
    [self sgr_apply];
    [self sgr_takeGlyph];
    return self;
}

- (UIImage *)playImage {
    return [UIImage systemImageNamed:@"play.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:17 weight:UIImageSymbolWeightSemibold]];
}

// Round, the glyph is drawn inside a disc of the fill colour; otherwise it is the plain play mark.
- (void)sgr_takeGlyph {
    if (_glyphOnly && _rounded) {
        CGSize size = CGSizeMake(24, 24);
        UIImage *glyph = [self playImage];
        UIColor *fill = _fill ?: UIColor.whiteColor;
        _glyph.image = [[[UIGraphicsImageRenderer alloc] initWithSize:size] imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            [fill setFill];
            [[UIBezierPath bezierPathWithOvalInRect:(CGRect){CGPointZero, size}] fill];
            [glyph drawInRect:CGRectInset((CGRect){CGPointZero, size}, 7, 7)];
        }];
    } else {
        _glyph.image = [self playImage];
    }
    _glyph.contentMode = UIViewContentModeCenter;
    [self setNeedsLayout];
}

// What the look, the accent and the asked-for colours add up to: a fill or a glass, and the colour
// the glyph and word take.
- (void)sgr_apply {
    UIColor *fill = _askedFill ?: UIColor.whiteColor;
    UIColor *content = _askedContent ?: (_pageAccent ?: UIColor.blackColor);
    _glass = _askedGlass && !UIAccessibilityIsReduceTransparencyEnabled();
    if (_glass) _glassTint = _askedTint ?: [fill colorWithAlphaComponent:0.35];
    _fill = fill;
    _glyph.tintColor = content;
    _word.textColor = content;
    self.backgroundColor = _glass ? UIColor.clearColor : fill;
    [self setNeedsLayout];
}

- (NSInteger)playLook { return _playLook; }

- (UIColor *)pageAccent { return _pageAccent; }

- (BOOL)glyphOnly { return _glyphOnly; }

- (BOOL)rounded { return _rounded; }

- (void)setPlayLook:(NSInteger)look {
    _playLook = look;
    [self sgr_apply];
}

- (void)setPageAccent:(UIColor *)accent {
    _pageAccent = accent;
    [self sgr_apply];
}

- (void)setContentColor:(UIColor *)color {
    _askedContent = color;
    [self sgr_apply];
}

- (void)setGlyphOnly:(BOOL)glyphOnly {
    _glyphOnly = glyphOnly;
    [self sgr_takeGlyph];
}

- (void)setRounded:(BOOL)rounded {
    _rounded = rounded;
    [self sgr_takeGlyph];
}

- (void)setFill:(UIColor *)fill {
    _askedFill = fill;
    [self sgr_apply];
}

- (void)setGlass:(BOOL)glass tint:(UIColor *)tint {
    _askedGlass = glass;
    _askedTint = tint;
    [self sgr_apply];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    self.layer.cornerRadius = bounds.size.height / 2;

    if (_glass) {
        if (!_glassView) {
            _glassView = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
            _glassView.userInteractionEnabled = NO;
            _glassView.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
            [self insertSubview:_glassView atIndex:0];
        }
        _glassView.hidden = NO;
        _glassView.frame = bounds;
        _glassView.layer.cornerRadius = bounds.size.height / 2;
        _glassView.clipsToBounds = YES;
    } else {
        _glassView.hidden = YES;
    }

    if (!_glyphOnly) {
        [_word sizeToFit];
        CGSize word = _word.bounds.size;
        CGFloat glyphSide = 24, total = glyphSide + 4 + ceil(word.width);
        CGFloat x = round((bounds.size.width - total) / 2);
        _glyph.frame = CGRectMake(x, round((bounds.size.height - glyphSide) / 2), glyphSide, glyphSide);
        _word.frame = CGRectMake(CGRectGetMaxX(_glyph.frame) - 6, round((bounds.size.height - word.height) / 2), word.width, word.height);
    } else {
        CGFloat side = _rounded ? MIN(round(bounds.size.height * 1.15), bounds.size.width) : bounds.size.height;
        _glyph.frame = CGRectMake(round((bounds.size.width - side) / 2), round((bounds.size.height - side) / 2), side, side);
    }
}

@end
