// Album redesign: the settings previews (AlbumPreview.h).
#import "AlbumPreview.h"
#import "Album.h"
#import "AlbumParts.h"
#import "CoverParts.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"

#pragma mark - SGRAlbumPreviewTrackList

static NSString *const kPreviewTitles[] = {@"Starboy", @"Party Monster", @"False Alarm", @"Reminder", @"Rockin’"};
static NSString *const kPreviewGuests[] = {@"The Weeknd, Daft Punk", @"The Weeknd", @"The Weeknd", @"The Weeknd", @"The Weeknd"};
static const NSUInteger kPreviewRows = 5;
static const CGFloat kPreviewRowHeight = 30;

@implementation SGRAlbumPreviewTrackList {
    NSArray<UILabel *> *_titleLabels;
    NSArray<UILabel *> *_guestLabels;
    NSArray<UILabel *> *_numberLabels;
    NSArray<UILabel *> *_countLabels;
    BOOL _placed;
}

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    NSMutableArray *titles = [NSMutableArray array], *guests = [NSMutableArray array];
    NSMutableArray *numbers = [NSMutableArray array], *counts = [NSMutableArray array];
    for (NSUInteger i = 0; i < kPreviewRows; i++) {
        UILabel *number = [self label:[NSString stringWithFormat:@"%lu", (unsigned long)(i + 1)] font:[UIFont systemFontOfSize:12] color:SGRTertiary()];
        UILabel *title = [self label:kPreviewTitles[i] font:[UIFont systemFontOfSize:14 weight:UIFontWeightMedium] color:SGRPrimary()];
        UILabel *guest = [self label:kPreviewGuests[i] font:[UIFont systemFontOfSize:12] color:SGRSecondary()];
        UILabel *count = [self label:@"1.2M" font:[UIFont systemFontOfSize:11] color:SGRTertiary()];
        [numbers addObject:number], [titles addObject:title], [guests addObject:guest], [counts addObject:count];
        for (UILabel *label in @[number, title, guest, count]) [self addSubview:label];
    }
    _numberLabels = numbers, _titleLabels = titles, _guestLabels = guests, _countLabels = counts;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    return self;
}

- (UILabel *)label:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = font;
    label.textColor = color;
    return label;
}

- (CGFloat)rowAt:(NSUInteger)index hidingArtists:(BOOL)hide {
    return index * ([self rowHeight:hide]);
}

- (CGFloat)rowHeight:(BOOL)hide {
    return hide ? kPreviewRowHeight - 12 : kPreviewRowHeight;
}

- (CGFloat)heightHidingArtists:(BOOL)hide {
    return kPreviewRows * [self rowHeight:hide];
}

- (void)placeHidingArtists:(BOOL)hide {
    CGFloat width = self.bounds.size.width, y = 0;
    for (NSUInteger i = 0; i < kPreviewRows; i++) {
        CGFloat height = [self rowHeight:hide];
        _numberLabels[i].frame = CGRectMake(0, y, 20, height);
        _guestLabels[i].hidden = hide;
        _guestLabels[i].frame = CGRectMake(28, y + height - 14, MAX(0, width - 60), 12);
        _titleLabels[i].frame = CGRectMake(28, y + (hide ? 0 : 2), MAX(0, width - 60), 16);
        _countLabels[i].frame = CGRectMake(MAX(0, width - 34), y, 34, height);
        _countLabels[i].hidden = !_counts;
        _numberLabels[i].hidden = !_numbers;
        y += height;
    }
    _placed = YES;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self placeHidingArtists:_guestLabels.firstObject.hidden];
}

- (void)setCounts:(BOOL)counts {
    _counts = counts;
    [self placeHidingArtists:_guestLabels.firstObject.hidden];
}

- (void)setNumbers:(BOOL)numbers {
    _numbers = numbers;
    [self placeHidingArtists:_guestLabels.firstObject.hidden];
}

@end

#pragma mark - SGRAlbumPreviewCard

static NSString *const kCoverNames[] = {@"Apple Music", @"Community", @"Spotify"};
static NSString *const kLogoNames[] = {@"Community", @"Your own", @"Spotify"};

@implementation SGRAlbumPreviewCard {
    NSInteger _style;
    UIView *_cover;
    UIView *_disc;
    UIView *_logo;
    UILabel *_creator;
    UILabel *_kind;
    UIView *_play;
    UILabel *_playGlyph;
    UIView *_avatar;
    UIView *_logoBar;
    UILabel *_sourceLine;
    SGRAlbumFootDate *_footDate;
    NSMutableDictionary<NSString *, UIView *> *_parts;
    NSMutableSet<NSString *> *_leaving;
    UIColor *_pageColor;
    BOOL _shown;
    BOOL _paused;
    BOOL _roundPlay;
    SGRAlbumPreviewTrackList *_tracks;
}

- (instancetype)initFrom:(NSInteger)style {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _style = style;
    _parts = [NSMutableDictionary dictionary];
    _leaving = [NSMutableSet set];
    _pageColor = SGRNeutralField();
    self.backgroundColor = _pageColor;
    self.clipsToBounds = YES;

    _cover = [[UIView alloc] initWithFrame:CGRectZero];
    _cover.backgroundColor = [UIColor colorWithWhite:0.28 alpha:1];
    _cover.layer.cornerRadius = 6;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_cover];

    _creator = [self labelWithText:@"The Weeknd" font:[UIFont systemFontOfSize:11] color:SGRSecondary()];
    _kind = [self labelWithText:@"Album · 2016" font:[UIFont systemFontOfSize:10] color:SGRTertiary()];
    _play = [[UIView alloc] initWithFrame:CGRectZero];
    _play.layer.cornerRadius = 10;
    _tracks = [[SGRAlbumPreviewTrackList alloc] initWithFrame:CGRectZero];
    [self addParts];
    return self;
}

- (UILabel *)labelWithText:(NSString *)text font:(UIFont *)font color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = font;
    label.textColor = color;
    return label;
}

#pragma mark cover

- (UIView *)makeHero {
    return _cover;
}

- (NSInteger)coverStyle {
    return SGInt(SGRKeyAlbumCover, 0);
}

- (void)showCoverStyle {
    [self layoutPage:NO];
}

- (void)putDiscOn:(UIView *)cover animated:(BOOL)animated {
    if (!cover) return;
    if (!_disc) {
        _disc = [[UIView alloc] initWithFrame:CGRectZero];
        _disc.layer.cornerRadius = 4;
        [self insertSubview:_disc belowSubview:cover];
        _disc.layer.borderWidth = 1;
        _disc.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.12].CGColor;
    }
    _disc.hidden = NO;
    CGRect frame = cover.frame;
    CGFloat offset = animated ? 12 : 8;
    _disc.frame = CGRectOffset(CGRectInset(frame, 4, 5), offset, 0);
    // A silver disc is the fallback: with it off, an album is drawn as one with no print at all.
    _disc.backgroundColor = SGEnabled(SGRKeyAlbumDiscFallback) ? [UIColor colorWithWhite:0.72 alpha:1]
                                                                : [UIColor colorWithWhite:0.24 alpha:1];
    _disc.layer.transform = SGEnabled(SGRKeyAlbumDiscTilt) ? CATransform3DMakeRotation(0.22, 0, 0, 1) : CATransform3DIdentity;
}

- (void)askForDisc {
    if (!_disc) [self putDiscOn:_cover animated:NO];
}

- (void)askForLogo {
    if (!_logo) {
        _logo = [[UIView alloc] initWithFrame:CGRectZero];
        _logo.backgroundColor = SGRPrimary();
        _logo.layer.cornerRadius = 2;
        [self addSubview:_logo];
    }
}

#pragma mark text

- (void)layoutText {
    CGFloat width = self.bounds.size.width;
    BOOL artistPicture = SGEnabled(SGRKeyAlbumArtistPicture);
    CGFloat x = CGRectGetMaxX(_cover.frame) + 10;
    _avatar.hidden = !artistPicture;
    _avatar.frame = CGRectMake(x, 20, 12, 12);
    CGFloat textX = artistPicture ? x + 16 : x;
    _creator.frame = CGRectMake(textX, 17, MAX(0, width - textX - 10), 14);
    _kind.frame = CGRectMake(textX, 33, MAX(0, width - textX - 10), 12);
    BOOL logos = SGEnabled(SGRKeyAlbumLogos);
    _creator.hidden = logos;
    _logoBar.hidden = !logos;
    _logoBar.frame = CGRectMake(textX, 20, MIN(56, MAX(0, width - textX - 10)), 9);
}

- (void)placeCreatorIn:(CGRect)rect leading:(BOOL)leading {
    _creator.frame = rect;
    _creator.textAlignment = leading ? NSTextAlignmentLeft : NSTextAlignmentCenter;
}

- (CGFloat)placeHeader:(BOOL)beside style:(NSInteger)style {
    CGFloat coverSide = beside ? 54 : 64;
    _cover.frame = CGRectMake(10, 10, coverSide, coverSide);
    return CGRectGetMaxY(_cover.frame) + 6;
}

- (void)placeLogoLeading:(BOOL)leading {
    [self askForLogo];
    _logo.frame = leading ? CGRectMake(10, 12, 40, 10) : CGRectMake(10, CGRectGetMaxY(_cover.frame) - 12, 40, 10);
}

#pragma mark play

- (void)dressPlay:(CGRect)rect roundPlay:(BOOL)round {
    _roundPlay = round;
    _play.frame = rect;
    _play.layer.cornerRadius = round ? CGRectGetHeight(rect) / 2 : 10;
    _playGlyph.frame = _play.bounds;
}

- (void)showPlay:(CGRect)rect roundPlay:(BOOL)round fill:(UIColor *)fill content:(UIColor *)content {
    [self dressPlay:rect roundPlay:round];
    _play.backgroundColor = fill ?: SGRPrimary();
    _playGlyph.textColor = content ?: SGRNeutralField();
    _play.hidden = NO;
}

#pragma mark parts

- (void)addParts {
    _avatar = [[UIView alloc] initWithFrame:CGRectZero];
    _avatar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
    _avatar.layer.cornerRadius = 6;
    [self addSubview:_avatar];

    _logoBar = [[UIView alloc] initWithFrame:CGRectZero];
    _logoBar.backgroundColor = SGRPrimary();
    _logoBar.layer.cornerRadius = 2;
    [self addSubview:_logoBar];

    _sourceLine = [self labelWithText:@"" font:[UIFont systemFontOfSize:10] color:SGRTertiary()];
    [self addSubview:_sourceLine];

    _footDate = [[SGRAlbumFootDate alloc] initWithFrame:CGRectZero];
    _footDate.font = [UIFont systemFontOfSize:10];
    _footDate.textColor = SGRTertiary();
    _footDate.textAlignment = NSTextAlignmentRight;
    [self addSubview:_footDate];

    _playGlyph = [self labelWithText:@"▶" font:[UIFont systemFontOfSize:9 weight:UIFontWeightBold] color:SGRNeutralField()];
    _playGlyph.textAlignment = NSTextAlignmentCenter;
    [_play addSubview:_playGlyph];

    [self addPart:0 view:_creator key:@"creator"];
    [self addPart:1 view:_kind key:@"kind"];
    [self addPart:2 view:_play key:@"play"];
    [self addPart:3 view:_tracks key:@"tracks"];
    for (NSString *key in @[@"notes", @"moreBy", @"videos", @"concerts", @"merch", @"youMightLike", @"copyright"]) {
        UIView *line = [[UIView alloc] initWithFrame:CGRectZero];
        line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        line.layer.cornerRadius = 2;
        [self addPart:4 view:line key:key];
    }
    _creator.userInteractionEnabled = _kind.userInteractionEnabled = _play.userInteractionEnabled = NO;
}

- (void)addPart:(NSInteger)kind view:(UIView *)view key:(NSString *)key {
    if (!view || !key) return;
    _parts[key] = view;
    if (view.superview != self) [self addSubview:view];
}

- (NSString *)keyOf:(id)part {
    if ([part isKindOfClass:NSString.class]) return part;
    for (NSString *key in _parts) if (_parts[key] == part) return key;
    return nil;
}

- (BOOL)leaving:(id)part {
    return [_leaving containsObject:[self keyOf:part]];
}

- (BOOL)sectionOff:(id)part {
    NSString *key = [self keyOf:part];
    if (!key.length) return NO;
    if ([key isEqualToString:@"moreBy"]) return SGEnabled(SGRKeyAlbumHideMoreBy);
    if ([key isEqualToString:@"videos"]) return SGEnabled(SGRKeyAlbumHideVideos);
    if ([key isEqualToString:@"concerts"]) return SGEnabled(SGRKeyAlbumHideConcerts);
    if ([key isEqualToString:@"merch"]) return SGEnabled(SGRKeyAlbumHideMerch);
    if ([key isEqualToString:@"youMightLike"]) return SGEnabled(SGRKeyAlbumHideYouMightLike);
    // The notes show under the tracks here, or not at all: under Play they are the header's.
    if ([key isEqualToString:@"notes"]) return SGHidden(SGRKeyAlbumHideNotes) || SGInt(SGRKeyAlbumNotesPlace, 0) == 0;
    return NO;   // the copyright always stays
}

- (void)holdLeaving:(id)part {
    NSString *key = [self keyOf:part];
    if (key) [_leaving addObject:key];
}

- (UIView *)partFor:(id)part {
    NSString *key = [self keyOf:part];
    return key ? _parts[key] : nil;
}

- (void)showPartFor:(id)part {
    UIView *view = [self partFor:part];
    view.hidden = [self sectionOff:part] || [self leaving:part];
}

- (CGRect)ringRectFor:(id)part {
    UIView *view = [self partFor:part];
    return view && !view.hidden ? CGRectInset(view.frame, -3, -3) : CGRectZero;
}

- (void)ringSoonFor:(id)part {
    UIView *view = [self partFor:part];
    if (!view || view.hidden) return;
    view.layer.borderWidth = 1;
    view.layer.borderColor = SGRAccent().CGColor;
    view.layer.cornerRadius = MAX(2, view.layer.cornerRadius);
}

// Every key the Albums page stores is read here, on the pass after it is stored: the preview is what
// the page is for, so it draws the switch, not a name of it.
- (void)layoutPage:(BOOL)animated {
    CGFloat width = self.bounds.size.width;
    if (width <= 0) return;
    _style = SGInt(SGRKeyAlbumHeaderStyle, 0);
    [self placeHeader:NO style:_style];
    [self layoutText];
    if ([self coverStyle] == 1) [self putDiscOn:_cover animated:animated];
    else if (_disc) _disc.hidden = YES;

    BOOL round = _style == 1;
    BOOL glass = SGEnabled(SGRKeyAlbumGlassControls);
    CGFloat playW = round ? 26 : 64, playH = round ? 26 : 20;
    CGFloat playX = _style == 2 ? width - playW - 10 : 10;
    [self showPlay:CGRectMake(playX, 62, playW, playH) roundPlay:round
              fill:glass ? [[UIColor whiteColor] colorWithAlphaComponent:0.18] : SGRPrimary()
           content:glass ? SGRPrimary() : SGRNeutralField()];

    _tracks.frame = CGRectMake(10, 96, width - 20, 44);
    _tracks.counts = SGInt(SGRKeyAlbumPlayCounts, 0) != 0;
    _tracks.numbers = SGEnabled(SGRKeyAlbumTrackNumbers);
    [_tracks placeHidingArtists:SGHidden(SGRKeyHideAlbumArtists)];

    CGFloat y = 148;
    for (NSString *key in @[@"notes", @"moreBy", @"videos", @"concerts", @"merch", @"youMightLike", @"copyright"]) {
        UIView *line = _parts[key];
        CGFloat height = [key isEqualToString:@"notes"] ? 10 : 6;
        line.frame = CGRectMake(10, y, width - 20, height);
        y += height + 5;
        [self showPartFor:key];
    }

    NSInteger coverSource = MIN(MAX(0, SGInt(SGRKeyAlbumCoverSources, 0)), 2);
    NSInteger logoSource = MIN(MAX(0, SGInt(SGRKeyAlbumLogoSources, 0)), 2);
    _sourceLine.text = [NSString stringWithFormat:@"Cover: %@ · Logo: %@%@", kCoverNames[coverSource], kLogoNames[logoSource],
                        SGEnabled(SGRKeyAlbumLooks) ? @" · ♥ Looks" : @""];
    _sourceLine.frame = CGRectMake(10, CGRectGetHeight(self.bounds) - 16, MAX(0, width - 120), 12);
    _footDate.text = @"November 25, 2016";
    _footDate.frame = CGRectMake(width - 110, CGRectGetHeight(self.bounds) - 16, 100, 12);

    if (animated) {
        [UIView animateWithDuration:SGRCrossfade animations:^{ [self layoutIfNeeded]; }];
    }
}

- (UIView *)ownLine { return _parts[@"kind"]; }
- (UIView *)notes { return _parts[@"notes"]; }
- (UIView *)moreBy { return _parts[@"moreBy"]; }
- (UIView *)videos { return _parts[@"videos"]; }
- (UIView *)concerts { return _parts[@"concerts"]; }
- (UIView *)merch { return _parts[@"merch"]; }
- (UIView *)youMightLike { return _parts[@"youMightLike"]; }
- (UIView *)copyright { return _parts[@"copyright"]; }

- (void)firstShown {
    if (_shown) return;
    _shown = YES;
    [self layoutPage:NO];
}

- (void)showPageColor:(UIColor *)color {
    _pageColor = [color copy] ?: SGRNeutralField();
    self.backgroundColor = _pageColor;
}

- (void)conditionsChanged {
    [self layoutPage:NO];
}

- (BOOL)motionWanted { return !SGRReduceMotion(); }
- (BOOL)appleMotionWanted { return [self motionWanted] && !NSProcessInfo.processInfo.lowPowerModeEnabled; }
- (void)updateMotion { if (![self motionWanted]) _paused = YES; }
- (void)updateDrift { }
- (void)updateClip { }
- (void)setPinnedPaused:(BOOL)paused { _paused = paused; }

@end
