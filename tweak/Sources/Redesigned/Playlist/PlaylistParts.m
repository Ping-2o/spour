// The playlist area's own views and models (PlaylistParts.h), in Chroma's shapes.
//
// Nothing here hooks Spotify. What each method does was rebuilt from its name and from what the class
// holds, since the Chroma binary gives member lists and no code: the notes on each method say what the
// reconstruction rests on. The parts the page's hooks use (the place, the Liked Songs play colour) are
// kept to what those hooks can hand them, so nothing guesses at a Spotify view it has not seen.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Playlist.h"
#import "PlaylistParts.h"

#pragma mark - placing the header's block

@implementation SGRPlaylistPlace
@end

@implementation SGRPlaylistWidthProbe

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0 || width == self.appliedWidth) return;
    self.appliedWidth = width;
    UIView *layout = self.layout;
    if (!layout) return;
    CGRect frame = layout.frame;
    if (CGRectGetWidth(frame) == width) return;
    frame.size.width = width;
    layout.frame = frame;
    [layout setNeedsLayout];
}

@end

#pragma mark - Liked Songs

// Liked Songs' blue, a palette per look: the first is the blue Spotify gives it, the next two are
// warmer and cooler shifts of it for the other looks, and a light look lifts every colour. The stops
// run from the top of the wash to its bottom, and `play` is the lightest colour, which Play is drawn in.
static const SGRLikedPalette kLikedPalettes[] = {
    // dark, look 0: Spotify's blue
    {{0x5038A0, 0x3E5AA8, 0x1E3264, 0x0E1A3C, 0x05050F}, {0.00, 0.26, 0.52, 0.78, 1.00}, 5, 0x89B4E8},
    // dark, look 1: cooler
    {{0x2E4A8C, 0x1E3264, 0x14264F, 0x0A1633, 0x04040C}, {0.00, 0.28, 0.54, 0.80, 1.00}, 5, 0x9CC4F0},
    // dark, look 2: warmer
    {{0x6A3A96, 0x4A3488, 0x2A2058, 0x12102C, 0x05040C}, {0.00, 0.26, 0.52, 0.78, 1.00}, 5, 0xC0A8F0},
    // light, look 0: the same blue, lifted
    {{0xC6D4F2, 0xA8BEEA, 0x7E9BD8, 0x5470B4, 0x243A6E}, {0.00, 0.26, 0.52, 0.78, 1.00}, 5, 0x1E3264},
};
static const NSUInteger kLikedPaletteCount = sizeof(kLikedPalettes) / sizeof(kLikedPalettes[0]);

static UIColor *colorFromRGB(uint32_t rgb) {
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0
                            blue:(rgb & 0xFF) / 255.0 alpha:1];
}

@implementation SGRLikedBackdrop {
    CAGradientLayer *_wash;
    SGRLikedPalette _palette;
    CGFloat _height;
    CGFloat _down;
}

- (instancetype)initWithLook:(NSInteger)look light:(BOOL)light {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.backgroundColor = UIColor.clearColor;

    // The light palettes come after the dark ones, one per look.
    NSInteger looks = (NSInteger)kLikedPaletteCount / 2;
    NSInteger index = looks > 0 ? ((look % looks) + looks) % looks : 0;
    if (light && index + looks < (NSInteger)kLikedPaletteCount) index += looks;
    _palette = kLikedPalettes[index];

    _wash = [CAGradientLayer layer];
    _wash.startPoint = CGPointMake(0.5, 0);
    _wash.endPoint = CGPointMake(0.5, 1);
    [self.layer addSublayer:_wash];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _height = CGRectGetHeight(self.bounds);
    [self sgr_place];
}

// The wash covers the view and carries the palette's colours and stops. The colours are rebuilt only
// when it has none, as a palette never changes once the backdrop is made.
- (void)sgr_place {
    if (!_wash.colors) {
        NSMutableArray *colors = [NSMutableArray arrayWithCapacity:_palette.count];
        NSMutableArray *stops = [NSMutableArray arrayWithCapacity:_palette.count];
        for (NSUInteger i = 0; i < _palette.count && i < 5; i++) {
            [colors addObject:(id)colorFromRGB(_palette.colors[i]).CGColor];
            [stops addObject:@(_palette.stops[i])];
        }
        _wash.colors = colors;
        _wash.locations = stops;
    }
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _wash.frame = CGRectMake(0, -_down, CGRectGetWidth(self.bounds), MAX(_height, 1));
    [CATransaction commit];
}

// How far down the page has gone, in points: the wash slides up under it by as much, so the lightest
// part of the gradient stays where the header is as it collapses. Clamped to the wash's own height.
- (void)follow:(double)progress {
    CGFloat down = MIN(MAX((CGFloat)progress, 0), MAX(_height, 0));
    if (down == _down) return;
    _down = down;
    [self sgr_place];
}

- (UIColor *)playColor {
    return colorFromRGB(_palette.play);
}

@end

#pragma mark - chapters

@implementation SGRChapter
@end

@implementation SGRChapterPill

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    self.layer.cornerRadius = CGRectGetHeight(frame) / 2;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;

    _chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.down"]];
    _chevron.contentMode = UIViewContentModeScaleAspectFit;
    _chevron.tintColor = UIColor.whiteColor;
    _chevron.userInteractionEnabled = NO;
    [self addSubview:_chevron];

    self.accessibilityTraits = UIAccessibilityTraitButton;
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = 16;
    CGRect bounds = self.bounds;
    _chevron.frame = CGRectMake(round((bounds.size.width - side) / 2), round((bounds.size.height - side) / 2), side, side);
}

// The chevron turns over, so the pill reads as open or closed, and whoever listens for the control gets
// the touch it already sends. The turn is on the layer, so laying it out again does not undo it.
- (void)tapped {
    BOOL down = _chevron.transform.ty >= -0.01;
    _chevron.transform = down ? CGAffineTransformMakeScale(1, -1) : CGAffineTransformIdentity;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:highlighted ? 0.18 : 0.10];
}

@end

#pragma mark - the settings preview

// The parts the preview can point a ring at, by the key a settings row names.
static NSString *const kPartHero = @"hero", *const kPartTitle = @"title", *const kPartLine = @"line",
                *const kPartNote = @"note", *const kPartCreator = @"creator", *const kPartPlay = @"play",
                *const kPartPills = @"pills", *const kPartSongs = @"songs",
                *const kPartRecommended = @"recommended", *const kPartRule = @"rule";

@implementation SGRPlaylistPreviewCard {
    UIView *_page, *_hero, *_face, *_rule, *_pills, *_songs, *_recommended, *_stack;
    UILabel *_title, *_line, *_note;
    UIView *_play;
    UIView *_shuffle[2], *_add[2];
    UIColor *_pageColor;
    BOOL _longDescent;
    NSMutableSet *_leaving;
    UIView *_focus;
    CGFloat _laidShown;
    CAShapeLayer *_ring;
}

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;

    _page = [UIView new];
    _page.layer.cornerRadius = 20;
    _page.layer.cornerCurve = kCACornerCurveContinuous;
    _page.clipsToBounds = YES;
    _page.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1];
    [self addSubview:_page];

    _hero = [UIView new];
    _hero.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1];
    [_page addSubview:_hero];

    _title = [self label:[UIFont systemFontOfSize:26 weight:UIFontWeightBold] color:UIColor.whiteColor lines:1];
    _line = [self label:[UIFont systemFontOfSize:13 weight:UIFontWeightMedium] color:SGRSecondary() lines:1];
    _note = [self label:[UIFont systemFontOfSize:13 weight:UIFontWeightRegular] color:SGRSecondary() lines:2];
    _face = [UIView new];
    _face.backgroundColor = [UIColor colorWithWhite:1 alpha:0.22];
    _face.layer.cornerRadius = 9;
    _rule = [UIView new];
    _rule.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    _play = [UIView new];
    _play.backgroundColor = UIColor.whiteColor;
    _play.layer.cornerRadius = 22;

    for (int i = 0; i < 2; i++) {
        _shuffle[i] = [UIView new];
        _shuffle[i].backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
        _shuffle[i].layer.cornerRadius = 18;
        _add[i] = [UIView new];
        _add[i].backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
        _add[i].layer.cornerRadius = 18;
        [_page addSubview:_shuffle[i]];
        [_page addSubview:_add[i]];
    }

    _stack = [UIView new];
    [_page addSubview:_stack];

    _ring = [CAShapeLayer layer];
    _ring.fillColor = UIColor.clearColor.CGColor;
    _ring.strokeColor = SGRAccentColor() ? SGRAccentColor().CGColor : UIColor.whiteColor.CGColor;
    _ring.lineWidth = 2;
    _ring.opacity = 0;
    [self.layer addSublayer:_ring];

    _leaving = [NSMutableSet set];
    return self;
}

- (UILabel *)label:(UIFont *)font color:(UIColor *)color lines:(NSInteger)lines {
    UILabel *label = [UILabel new];
    label.font = font;
    label.textColor = color;
    label.numberOfLines = lines;
    return label;
}

- (void)firstShown {
    _title.text = @"Playlist";
    _line.text = @"You • 24 songs";
    _note.text = @"A small page, the rows above drawing on it.";
    [self addParts];
    [self layoutPage:NO];
}

// The pills, the songs and the recommended block under the controls, each a row of plain shapes: the
// preview only has to show what a switch takes away, so nothing in it is a real control.
- (void)addParts {
    if (_pills) return;
    _pills = [UIView new];
    _songs = [UIView new];
    _recommended = [UIView new];
    for (UIView *part in @[_pills, _songs, _recommended]) [_stack addSubview:part];

    for (int i = 0; i < 3; i++) {
        UIView *pill = [UIView new];
        pill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
        pill.layer.cornerRadius = 12;
        [_pills addSubview:pill];
    }
    for (int i = 0; i < 4; i++) {
        UIView *art = [UIView new];
        art.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
        art.layer.cornerRadius = 4;
        UIView *name = [UIView new];
        name.backgroundColor = [UIColor colorWithWhite:1 alpha:0.20];
        name.layer.cornerRadius = 3;
        UIView *sub = [UIView new];
        sub.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
        sub.layer.cornerRadius = 3;
        [_songs addSubview:art];
        [_songs addSubview:name];
        [_songs addSubview:sub];
    }
    UIView *heading = [UIView new];
    heading.backgroundColor = [UIColor colorWithWhite:1 alpha:0.20];
    heading.layer.cornerRadius = 3;
    [_recommended addSubview:heading];
    for (int i = 0; i < 2; i++) {
        UIView *row = [UIView new];
        row.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
        row.layer.cornerRadius = 4;
        [_recommended addSubview:row];
    }
}

- (void)layoutPage:(BOOL)animated {
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width < 40) return;
    CGFloat pageHeight = width * 1.35;
    _page.frame = CGRectMake(0, 0, width, pageHeight);
    CGFloat heroHeight = round(pageHeight * 0.46);
    _hero.frame = CGRectMake(0, 0, width, heroHeight);
    CGFloat side = 16;
    _title.frame = CGRectMake(side, heroHeight - 58, width - side * 2, 32);
    _line.frame = CGRectMake(side, heroHeight - 30, width - side * 2, 16);
    _face.frame = CGRectMake(side, heroHeight + 12, 18, 18);
    _note.frame = CGRectMake(side + 26, heroHeight + 8, width - side * 2 - 26, 34);
    _rule.frame = CGRectMake(side, heroHeight + 50, width - side * 2, 1);
    _play.frame = CGRectMake(side, heroHeight + 60, 44, 44);
    _shuffle[0].frame = CGRectMake(width - side - 36, heroHeight + 60, 36, 36);
    _add[0].frame = CGRectMake(width - side - 36 - 44, heroHeight + 60, 36, 36);
    _stack.frame = CGRectMake(side, heroHeight + 118, width - side * 2, pageHeight - heroHeight - 118);

    CGFloat y = 0, rowWidth = CGRectGetWidth(_stack.bounds);
    CGFloat pillWidth = (rowWidth - 8) / 3;
    for (NSUInteger i = 0; i < _pills.subviews.count; i++) _pills.subviews[i].frame = CGRectMake(i * (pillWidth + 4), 0, pillWidth, 24);
    _pills.frame = CGRectMake(0, y, rowWidth, 24);
    y += 34; _songs.frame = CGRectMake(0, y, rowWidth, 4 * 40);
    for (NSUInteger i = 0; i < 4; i++) {
        CGFloat top = i * 40;
        _songs.subviews[i * 3].frame = CGRectMake(0, top, 32, 32);
        _songs.subviews[i * 3 + 1].frame = CGRectMake(42, top + 4, rowWidth * 0.55, 8);
        _songs.subviews[i * 3 + 2].frame = CGRectMake(42, top + 18, rowWidth * 0.35, 7);
    }
    y += 4 * 40 + 12; _recommended.frame = CGRectMake(0, y, rowWidth, 88);
    _recommended.subviews[0].frame = CGRectMake(0, 0, rowWidth * 0.4, 10);
    _recommended.subviews[1].frame = CGRectMake(0, 20, rowWidth, 28);
    _recommended.subviews[2].frame = CGRectMake(0, 54, rowWidth, 28);
    (void)animated;
}

- (UIView *)partFor:(id)part {
    if ([part isEqual:kPartHero]) return _hero;
    if ([part isEqual:kPartTitle]) return _title;
    if ([part isEqual:kPartLine]) return _line;
    if ([part isEqual:kPartNote]) return _note;
    if ([part isEqual:kPartCreator]) return _face;
    if ([part isEqual:kPartPlay]) return _play;
    if ([part isEqual:kPartPills]) return _pills;
    if ([part isEqual:kPartSongs]) return _songs;
    if ([part isEqual:kPartRecommended]) return _recommended;
    if ([part isEqual:kPartRule]) return _rule;
    return nil;
}

// A ring round the part a row changed, faded out again: the row itself may be off, so the ring is the
// only thing that can say where it would have been.
- (void)showPartFor:(id)part {
    UIView *view = [self partFor:part];
    if (!view) return;
    _focus = view;
    [self layoutPage:NO];
    CGRect rect = [self ringRectFor:part];
    UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:8];
    _ring.path = path.CGPath;
    _ring.opacity = 1;
    _ring.frame = CGRectMake(0, 0, CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
    CABasicAnimation *fade = [CABasicAnimation animationWithKeyPath:@"opacity"];
    fade.fromValue = @1;
    fade.toValue = @0;
    fade.duration = 1.2;
    [_ring addAnimation:fade forKey:@"fade"];
}

- (CGRect)ringRectFor:(id)part {
    UIView *view = [self partFor:part];
    if (!view) return CGRectZero;
    return CGRectInset([view convertRect:view.bounds toView:self], -4, -4);
}

// The cover of the page is a wash of the field's colour; taking it again only re-tints, so it is safe on
// every pass.
- (void)takeCover {
    UIColor *color = _pageColor ?: SGRNeutralField();
    _hero.backgroundColor = color;
}

@end
