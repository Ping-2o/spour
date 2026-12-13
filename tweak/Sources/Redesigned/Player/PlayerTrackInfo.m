#include <math.h>
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Navigation/Links.h"
#import "PlayerTrackInfo.h"

static UILabel *SGRTrackLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

#pragma mark - the menu's groups

@implementation SGRTrackMenuGroups

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _tiles = [NSMutableArray array];
    _main = [NSMutableArray array];
    _feedback = [NSMutableArray array];
    _more = [NSMutableArray array];
    _destructive = [NSMutableArray array];
    return self;
}

@end

@implementation SGRTrackMenuItem
@end

#pragma mark - the song map

@implementation SGRTrackMapView {
    UILabel *_tip, *_start, *_end;
    UIView *_playhead, *_guide;
    double _length;
    double _position;
}

- (instancetype)initWithInfo:(SGTrackInfo *)info accent:(UIColor *)accent {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _info = info;
    _accent = accent ?: SGRAccent();
    _length = info.durationMs / 1000.0;
    self.backgroundColor = UIColor.clearColor;
    self.opaque = NO;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Song map";
    self.accessibilityHint = @"Touch and drag to see the time and section, lift to play from there.";

    _tip = SGRTrackLabel(@"", SGRFont(UIFontTextStyleCaption2, UIFontWeightMedium, UIContentSizeCategoryExtraLarge), SGRSecondary());
    _start = SGRTrackLabel(@"0:00", SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRTertiary());
    _end = SGRTrackLabel([SGTrackInfo clock:_length], SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRTertiary());
    _end.textAlignment = NSTextAlignmentRight;
    _guide = [UIView new];
    _guide.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
    _playhead = [UIView new];
    _playhead.backgroundColor = _accent;
    _playhead.layer.cornerRadius = 1;
    for (UIView *view in @[_guide, _playhead, _tip, _start, _end]) [self addSubview:view];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pressed:)];
    [self addGestureRecognizer:pan];
    return self;
}

- (void)setAccent:(UIColor *)accent {
    _accent = accent ?: SGRAccent();
    _playhead.backgroundColor = _accent;
    [self setNeedsDisplay];
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(UIViewNoIntrinsicMetric, 96);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    _tip.frame = CGRectMake(0, 0, width, 16);
    _start.frame = CGRectMake(0, height - 14, 60, 14);
    _end.frame = CGRectMake(width - 60, height - 14, 60, 14);
    _guide.frame = CGRectMake(0, 18 + (height - 36) / 2, width, 1);
    [self placePlayhead];
}

- (void)setPosition:(double)position {
    _position = _length > 0 ? MAX(0, MIN(_length, position)) : MAX(0, position);
    [self placePlayhead];
}

- (double)position {
    return _position;
}

- (void)placePlayhead {
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    CGFloat x = _length > 0 ? _position / _length * width : 0;
    _playhead.frame = CGRectMake(x - 1, 18, 2, MAX(0, height - 36));
    NSUInteger section = [self sectionAt:_position];
    NSString *name = section != NSNotFound && section < _info.sections.count ? _info.sections[section].name : nil;
    _tip.text = [NSString stringWithFormat:@"%@  %@", [SGTrackInfo clock:_position], name ?: @""];
}

- (NSUInteger)sectionAt:(double)seconds {
    __block NSUInteger found = NSNotFound;
    [_info.sections enumerateObjectsUsingBlock:^(SGTrackSection *section, NSUInteger index, BOOL *stop) {
        if (seconds >= section.start && seconds < section.start + section.duration) {
            found = index;
            *stop = YES;
        }
    }];
    return found;
}

- (double)averageOf:(NSArray<NSNumber *> *)values from:(double)from step:(double)step over:(double)start to:(double)end {
    if (!values.count || step <= 0) return 0;
    double sum = 0;
    NSUInteger count = 0;
    for (NSUInteger index = 0; index < values.count; index++) {
        double time = from + index * step;
        if (time < start) continue;
        if (time > end) break;
        sum += values[index].doubleValue;
        count++;
    }
    return count ? sum / count : 0;
}

- (void)drawRect:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    CGFloat top = 18, bottom = height - 18, mid = (top + bottom) / 2;
    if (bottom <= top || width < 1) return;

    if (_length > 0 && _info.sections.count) {
        [_info.sections enumerateObjectsUsingBlock:^(SGTrackSection *section, NSUInteger index, BOOL *stop) {
            CGFloat x0 = section.start / self->_length * width;
            CGFloat x1 = (section.start + section.duration) / self->_length * width;
            CGRect block = CGRectMake(x0, top, MAX(0, x1 - x0), bottom - top);
            [[UIColor colorWithWhite:1 alpha:(index % 2 ? 0.08 : 0.05)] setFill];
            UIRectFill(block);
        }];
    }

    if (_length > 0 && _info.downbeats.count && _info.beats.count) {
        [[UIColor colorWithWhite:1 alpha:0.10] setFill];
        [_info.downbeats enumerateIndexesUsingBlock:^(NSUInteger index, BOOL *stop) {
            if (index >= self->_info.beats.count) { *stop = YES; return; }
            CGFloat x = self->_info.beats[index].doubleValue / self->_length * width;
            UIRectFill(CGRectMake(x, top, 1, bottom - top));
        }];
    }

    if (_length > 0 && _info.vocals.count && _info.vocalStep > 0) {
        CGContextSetStrokeColorWithColor(context, [self.accent colorWithAlphaComponent:0.55].CGColor);
        CGContextSetLineWidth(context, 1.5);
        CGContextBeginPath(context);
        BOOL began = NO;
        for (CGFloat x = 0; x <= width; x += 2) {
            double time = x / width * _length;
            double value = [self averageOf:_info.vocals from:_info.vocalStart step:_info.vocalStep over:time to:time + 2.0 / width * _length];
            CGFloat y = mid - value * (mid - top - 2);
            if (!began) { CGContextMoveToPoint(context, x, y); began = YES; }
            else CGContextAddLineToPoint(context, x, y);
        }
        CGContextStrokePath(context);
    }

    NSArray<NSArray<NSNumber *> *> *bands = @[_info.lows ?: @[], _info.mids ?: @[], _info.highs ?: @[]];
    NSArray<UIColor *> *bandColors = @[[self.accent colorWithAlphaComponent:0.25],
                                      [UIColor colorWithWhite:1 alpha:0.18],
                                      [UIColor colorWithWhite:1 alpha:0.30]];
    if (_length > 0 && _info.waveStep > 0) {
        [bands enumerateObjectsUsingBlock:^(NSArray<NSNumber *> *band, NSUInteger index, BOOL *stop) {
            if (!band.count) return;
            CGFloat share = 1.0 / bands.count;
            CGFloat base = top + (bottom - top) * share * index;
            CGFloat maxHeight = (bottom - top) * share;
            [bandColors[index] setFill];
            for (CGFloat x = 0; x < width; x += 2) {
                double time = x / width * self->_length;
                double value = [self averageOf:band from:0 step:self->_info.waveStep over:time to:time + 2.0 / width * self->_length];
                UIRectFill(CGRectMake(x, base + maxHeight * (1 - value), 1.5, maxHeight * value));
            }
        }];
    }

    [[UIColor colorWithWhite:1 alpha:0.10] setFill];
    UIRectFill(CGRectMake(0, mid, width, 1));
}

- (void)pressed:(UIPanGestureRecognizer *)pan {
    UIGestureRecognizerState state = pan.state;
    if (state != UIGestureRecognizerStateBegan && state != UIGestureRecognizerStateChanged && state != UIGestureRecognizerStateEnded) return;
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width < 1 || _length <= 0) return;
    CGPoint point = [pan locationInView:self];
    double seconds = MAX(0, MIN(_length, point.x / width * _length));
    self.position = seconds;
    if (state == UIGestureRecognizerStateEnded && self.seek) self.seek(seconds);
}

@end

#pragma mark - the hold

@implementation SGRTrackInfoHold

- (instancetype)initWithTitle:(UIView *)title {
    self = [super init];
    if (!self) return nil;
    _title = title;
    title.userInteractionEnabled = YES;
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)];
    press.minimumPressDuration = 0.5;
    press.delegate = self;
    [title addGestureRecognizer:press];
    return self;
}

- (void)held:(UILongPressGestureRecognizer *)press {
    if (press.state != UIGestureRecognizerStateBegan) return;
    if (self.onHold) self.onHold();
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldReceiveTouch:(UITouch *)touch {
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldBeRequiredToFailByGestureRecognizer:(UIGestureRecognizer *)other {
    return NO;
}

@end

#pragma mark - the sheet

@interface SGRTrackInfoSheet ()
- (void)add:(UIView *)view after:(double)gap;
- (void)heading:(NSString *)heading note:(NSString *)note;
- (UIView *)card:(UIView *)view inset:(UIEdgeInsets)inset;
- (UIView *)readoutColumn:(UIView *)value name:(NSString *)name;
- (UILabel *)readoutValue:(NSString *)value small:(BOOL)small;
- (UIView *)popularityBars:(NSInteger)popularity;
- (UIButton *)roundButton:(NSString *)symbol label:(NSString *)label action:(SEL)action;
- (UIButton *)storyArrow:(NSString *)symbol label:(NSString *)label action:(SEL)action;
- (void)addHero;
- (void)addReadout;
- (void)addMap;
- (void)addMood;
- (void)addAbout;
- (void)addLineage;
- (void)addCredits;
- (void)addRelease;
- (void)addNote:(NSString *)note gap:(double)gap;
- (void)rebuild;
- (void)showStory;
- (void)restory:(NSUInteger)index open:(BOOL)open;
- (void)previousStory;
- (void)nextStory;
- (void)toggleStory;
- (void)openStorySource;
- (void)movePlayhead;
- (void)seekTo:(double)seconds;
- (void)close;
- (void)share:(id)sender;
- (void)openURI:(NSString *)uri;
- (void)copyISRC:(id)sender;
- (void)followRelated:(UIButton *)button;
- (void)rowTapped:(UITapGestureRecognizer *)tap;
- (void)titleHeld;
- (UIImageView *)avatar:(SGTrackInfoPerson *)person side:(double)side;
- (UIView *)row:(SGTrackInfoPerson *)person hairline:(BOOL)hairline inset:(double)inset uri:(NSString *)uri;
- (UIView *)aiBadge;
@end

@implementation SGRTrackInfoSheet {
    NSString *_uri;
    SGTrackInfo *_info;
    BOOL _failed;
    UIScrollView *_scroll;
    UIStackView *_column;
    UILabel *_barTitle;
    SGRTrackMapView *_map;
    NSTimer *_tick;
    NSMutableArray *_tickets;
    NSUInteger _story;
    BOOL _storyOpen;
    UITextView *_storyText;
    UIButton *_storySource, *_storyMore, *_storyBack, *_storyNext;
    UILabel *_storyCount;
    SGRTrackInfoHold *_hold;
    UIImageView *_hero;
    UILabel *_heroTitle, *_heroArtist, *_heroAlbum;
    UIView *_storyBox;
}

- (instancetype)initWithInfo:(SGTrackInfo *)info {
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    _info = info;
    _uri = info.uri;
    _tickets = [NSMutableArray array];
    self.modalPresentationStyle = UIModalPresentationPageSheet;
    return self;
}

- (instancetype)initWithURI:(NSString *)uri {
    SPTPlayerState *state = SGPlayerState();
    SGTrackInfo *info = nil;
    if (uri.length && [SGURIString(state.track.URI) isEqual:uri]) {
        info = [SGTrackInfo infoForTrack:state.track state:state];
    }
    if (!info) {
        info = [SGTrackInfo new];
        info.uri = uri;
    }
    return [self initWithInfo:info];
}

- (void)dealloc {
    [_tick invalidate];
    for (id ticket in _tickets) [[NSNotificationCenter defaultCenter] removeObserver:ticket];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor colorWithWhite:0.06 alpha:1];
    self.view.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    _barTitle = SGRTrackLabel(_info.title ?: @"Track info", SGRFont(UIFontTextStyleHeadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _barTitle.lineBreakMode = NSLineBreakByTruncatingTail;
    _barTitle.numberOfLines = 1;
    [self.view addSubview:_barTitle];
    __weak SGRTrackInfoSheet *weakSelf = self;
    _hold = [[SGRTrackInfoHold alloc] initWithTitle:_barTitle];
    _hold.onHold = ^{ [weakSelf titleHeld]; };

    UIButton *close = [self roundButton:@"xmark" label:@"Close" action:@selector(close)];
    close.tag = 1;
    [self.view addSubview:close];
    UIButton *share = [self roundButton:@"square.and.arrow.up" label:@"Share" action:@selector(share:)];
    share.tag = 2;
    [self.view addSubview:share];

    _scroll = [UIScrollView new];
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];
    _column = [UIStackView new];
    _column.axis = UILayoutConstraintAxisVertical;
    _column.spacing = 14;
    _column.alignment = UIStackViewAlignmentFill;
    _column.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_column];
    [NSLayoutConstraint activateConstraints:@[
        [_column.leadingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.leadingAnchor constant:SGRSideMargin],
        [_column.trailingAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.trailingAnchor constant:-SGRSideMargin],
        [_column.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor constant:8],
        [_column.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor constant:-24],
        [_column.widthAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.widthAnchor constant:-2 * SGRSideMargin],
    ]];

    id ticket = [[NSNotificationCenter defaultCenter] addObserverForName:SGRNowPlayingArtworkDidChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        SGRTrackInfoSheet *strong = weakSelf;
        UIImage *image = note.userInfo[@"image"];
        if (strong && [image isKindOfClass:UIImage.class] && [note.userInfo[@"trackURI"] isEqual:strong->_uri]) strong->_hero.image = image;
    }];
    if (ticket) [_tickets addObject:ticket];

    [self rebuild];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [_tick invalidate];
    _tick = [NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(movePlayhead) userInfo:nil repeats:YES];
    [self movePlayhead];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [_tick invalidate];
    _tick = nil;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = CGRectGetWidth(self.view.bounds), top = self.view.safeAreaInsets.top;
    _barTitle.frame = CGRectMake(SGRSideMargin, top, MAX(0, width - 2 * SGRSideMargin - 96), 44);
    UIButton *close = [self.view viewWithTag:1], *share = [self.view viewWithTag:2];
    share.frame = CGRectMake(width - SGRSideMargin - 36, top + 4, 36, 36);
    close.frame = CGRectMake(width - SGRSideMargin - 36 - 44, top + 4, 36, 36);
    _scroll.frame = CGRectMake(0, top + 44, width, CGRectGetHeight(self.view.bounds) - top - 44);
}

- (BOOL)isPlaying {
    return SGPlayerState().isPlaying;
}

- (UIColor *)accent {
    return SGRAccent();
}

#pragma mark building blocks

- (void)add:(UIView *)view after:(double)gap {
    if (!view) return;
    [_column addArrangedSubview:view];
    NSArray *views = _column.arrangedSubviews;
    if (gap > 0 && views.count > 1) [_column setCustomSpacing:gap afterView:views[views.count - 2]];
}

- (void)heading:(NSString *)heading note:(NSString *)note {
    if (heading.length) {
        UILabel *label = SGRTrackLabel(heading.uppercaseString, SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge), SGRTertiary());
        [self add:label after:0];
    }
    if (note.length) {
        UILabel *label = SGRTrackLabel(note, SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRSecondary());
        [self add:label after:0];
    }
}

- (UIView *)card:(UIView *)view inset:(UIEdgeInsets)inset {
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    card.layer.cornerRadius = SGRRadiusCard;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    view.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:view];
    [NSLayoutConstraint activateConstraints:@[
        [view.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:inset.left],
        [view.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-inset.right],
        [view.topAnchor constraintEqualToAnchor:card.topAnchor constant:inset.top],
        [view.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-inset.bottom],
    ]];
    return card;
}

- (UILabel *)readoutValue:(NSString *)value small:(BOOL)small {
    UILabel *label = SGRTrackLabel(value, small ? SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraLarge)
                                                : SGRFont(UIFontTextStyleTitle3, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge),
                                   SGRPrimary());
    label.textAlignment = NSTextAlignmentCenter;
    return label;
}

- (UIView *)readoutColumn:(UIView *)value name:(NSString *)name {
    UILabel *label = [UILabel new];
    label.text = name;
    label.font = SGRFont(UIFontTextStyleCaption2, UIFontWeightMedium, UIContentSizeCategoryExtraLarge);
    label.textColor = SGRTertiary();
    label.textAlignment = NSTextAlignmentCenter;
    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:@[value, label]];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 2;
    return column;
}

- (UIView *)popularityBars:(NSInteger)popularity {
    UIStackView *bars = [UIStackView new];
    bars.axis = UILayoutConstraintAxisHorizontal;
    bars.spacing = 3;
    bars.alignment = UIStackViewAlignmentCenter;
    NSInteger filled = popularity < 0 ? 0 : (NSInteger)lround(MAX(0, MIN(100, popularity)) / 20.0);
    for (NSInteger index = 0; index < 5; index++) {
        UIView *bar = [UIView new];
        bar.backgroundColor = index < filled ? SGRAccent() : [UIColor colorWithWhite:1 alpha:0.14];
        bar.layer.cornerRadius = 1.5;
        [bar.widthAnchor constraintEqualToConstant:6].active = YES;
        [bar.heightAnchor constraintEqualToConstant:index < filled ? 14 - index : 6].active = YES;
        [bars addArrangedSubview:bar];
    }
    return bars;
}

- (UIButton *)roundButton:(NSString *)symbol label:(NSString *)label action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    button.tintColor = SGRPrimary();
    button.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    button.layer.cornerRadius = 18;
    button.accessibilityLabel = label;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIImageView *)avatar:(SGTrackInfoPerson *)person side:(double)side {
    UIImageView *avatar = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, side, side)];
    avatar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    avatar.layer.cornerRadius = side / 2;
    avatar.clipsToBounds = YES;
    avatar.contentMode = UIViewContentModeScaleAspectFill;
    UILabel *initial = SGRTrackLabel(person.name.length ? [person.name substringToIndex:1].uppercaseString : @"?", SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge), SGRSecondary());
    initial.textAlignment = NSTextAlignmentCenter;
    initial.translatesAutoresizingMaskIntoConstraints = NO;
    [avatar addSubview:initial];
    [NSLayoutConstraint activateConstraints:@[
        [initial.centerXAnchor constraintEqualToAnchor:avatar.centerXAnchor],
        [initial.centerYAnchor constraintEqualToAnchor:avatar.centerYAnchor],
    ]];
    [avatar.widthAnchor constraintEqualToConstant:side].active = YES;
    [avatar.heightAnchor constraintEqualToConstant:side].active = YES;
    return avatar;
}

- (UIView *)aiBadge {
    UILabel *badge = SGRTrackLabel(@"AI", SGRFont(UIFontTextStyleCaption2, UIFontWeightBold, UIContentSizeCategoryExtraLarge), SGRTertiary());
    badge.textAlignment = NSTextAlignmentCenter;
    badge.layer.cornerRadius = 4;
    badge.clipsToBounds = YES;
    badge.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    [badge.widthAnchor constraintEqualToConstant:22].active = YES;
    [badge.heightAnchor constraintEqualToConstant:14].active = YES;
    return badge;
}

- (UIView *)row:(SGTrackInfoPerson *)person hairline:(BOOL)hairline inset:(double)inset uri:(NSString *)uri {
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 10;
    row.alignment = UIStackViewAlignmentCenter;
    [row addArrangedSubview:[self avatar:person side:28]];
    UIStackView *text = [UIStackView new];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 1;
    [text addArrangedSubview:SGRTrackLabel(person.name ?: @"", SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryExtraLarge), SGRPrimary())];
    UILabel *role = SGRTrackLabel(person.role ?: @"", SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRSecondary());
    [text addArrangedSubview:role];
    [row addArrangedSubview:text];
    if (person.ai) [row addArrangedSubview:[self aiBadge]];
    UIView *result = row;
    if (hairline) {
        UIView *line = [UIView new];
        line.backgroundColor = SGRHairline();
        [line.heightAnchor constraintEqualToConstant:1 / UIScreen.mainScreen.scale].active = YES;
        UIStackView *box = [[UIStackView alloc] initWithArrangedSubviews:@[row, line]];
        box.axis = UILayoutConstraintAxisVertical;
        box.spacing = MAX(0, inset);
        result = box;
    }
    if (uri.length) {
        result.userInteractionEnabled = YES;
        objc_setAssociatedObject(result, @selector(openURI:), uri, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [result addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(rowTapped:)]];
    }
    return result;
}

- (void)rowTapped:(UITapGestureRecognizer *)tap {
    [self openURI:objc_getAssociatedObject(tap.view, @selector(openURI:))];
}

- (UIButton *)storyArrow:(NSString *)symbol label:(NSString *)label action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    button.tintColor = SGRSecondary();
    button.accessibilityLabel = label;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

#pragma mark sections

- (void)addHero {
    _hero = [[UIImageView alloc] initWithFrame:CGRectZero];
    _hero.image = SGRNowPlayingArtwork(NULL, NULL);
    _hero.contentMode = UIViewContentModeScaleAspectFill;
    _hero.layer.cornerRadius = SGRRadiusArtwork;
    _hero.layer.cornerCurve = kCACornerCurveContinuous;
    _hero.clipsToBounds = YES;
    [_hero.widthAnchor constraintEqualToConstant:88].active = YES;
    [_hero.heightAnchor constraintEqualToConstant:88].active = YES;

    _heroTitle = SGRTrackLabel(_info.title ?: @"", SGRFont(UIFontTextStyleTitle2, UIFontWeightBold, UIContentSizeCategoryAccessibilityLarge), SGRPrimary());
    _heroArtist = SGRTrackLabel([_info.artists componentsJoinedByString:@", "] ?: @"", SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge), SGRSecondary());
    _heroAlbum = SGRTrackLabel(_info.albumName ?: @"", SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRTertiary());

    UIStackView *text = [UIStackView new];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 3;
    for (UIView *view in @[_heroTitle, _heroArtist, _heroAlbum]) [text addArrangedSubview:view];

    UIStackView *hero = [[UIStackView alloc] initWithArrangedSubviews:@[_hero, text]];
    hero.axis = UILayoutConstraintAxisHorizontal;
    hero.spacing = 14;
    hero.alignment = UIStackViewAlignmentCenter;
    [self add:hero after:6];
}

- (void)addReadout {
    NSMutableArray<UIView *> *items = [NSMutableArray array];
    if (_info.bpm > 0) [items addObject:[self readoutColumn:[self readoutValue:[NSString stringWithFormat:@"%.0f", _info.bpm] small:NO] name:@"BPM"]];
    if (_info.key.length || _info.camelot.length) {
        NSString *key = _info.key.length ? _info.key : _info.camelot;
        [items addObject:[self readoutColumn:[self readoutValue:key small:NO] name:_info.camelot.length && _info.key.length ? [NSString stringWithFormat:@"Key · %@", _info.camelot] : @"Key"]];
    }
    if (_info.durationMs > 0) [items addObject:[self readoutColumn:[self readoutValue:[SGTrackInfo clock:_info.durationMs / 1000.0] small:NO] name:@"Length"]];
    if (_info.popularity >= 0) {
        UIView *bars = [self popularityBars:_info.popularity];
        [items addObject:[self readoutColumn:bars name:[NSString stringWithFormat:@"Popularity %ld", (long)_info.popularity]]];
    }
    if (_info.plays) [items addObject:[self readoutColumn:[self readoutValue:_info.plays.stringValue small:NO] name:@"Plays"]];
    if (!items.count) return;

    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:items];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.distribution = UIStackViewDistributionFillEqually;
    row.alignment = UIStackViewAlignmentTop;
    [self add:[self card:row inset:UIEdgeInsetsMake(12, 10, 12, 10)] after:0];
}

- (void)addMap {
    if (_info.durationMs <= 0) return;
    [self heading:@"Song Map" note:nil];
    _map = [[SGRTrackMapView alloc] initWithInfo:_info accent:SGRAccent()];
    __weak SGRTrackInfoSheet *weakSelf = self;
    _map.seek = ^(double seconds) {
        [weakSelf seekTo:seconds];
    };
    [self add:_map after:0];
    if (_info.vocals.count) {
        [self add:SGRTrackLabel(@"Accent where the voice sings", SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRTertiary()) after:2];
    }
}

- (void)seekTo:(double)seconds {
    id<SPTPlayer> player = SGPlayer();
    if ([player respondsToSelector:@selector(seekTo:)]) [player seekTo:seconds];
}

- (void)addMood {
    if (!_info.tags.count) return;
    [self heading:@"Mood & Genre" note:nil];
    UIStackView *row = [UIStackView new];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.spacing = 6;
    for (SGTrackInfoTag *tag in _info.tags) {
        UILabel *label = SGRTrackLabel(tag.text, SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge), SGRPrimary());
        label.textAlignment = NSTextAlignmentCenter;
        UIView *chip = [UIView new];
        chip.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.22 + 0.5 * MAX(0, MIN(1, tag.weight))];
        chip.layer.cornerRadius = 12;
        chip.layer.cornerCurve = kCACornerCurveContinuous;
        label.translatesAutoresizingMaskIntoConstraints = NO;
        [chip addSubview:label];
        [NSLayoutConstraint activateConstraints:@[
            [label.leadingAnchor constraintEqualToAnchor:chip.leadingAnchor constant:10],
            [label.trailingAnchor constraintEqualToAnchor:chip.trailingAnchor constant:-10],
            [label.topAnchor constraintEqualToAnchor:chip.topAnchor constant:4],
            [label.bottomAnchor constraintEqualToAnchor:chip.bottomAnchor constant:-4],
        ]];
        [chip setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [row addArrangedSubview:chip];
    }
    [self add:row after:0];
}

- (void)addAbout {
    if (!_info.stories.count) return;
    [self heading:@"About the Song" note:nil];

    _storyText = [UITextView new];
    _storyText.editable = NO;
    _storyText.scrollEnabled = NO;
    _storyText.backgroundColor = UIColor.clearColor;
    _storyText.textColor = SGRSecondary();
    _storyText.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
    _storyText.textContainerInset = UIEdgeInsetsZero;
    _storyText.textContainer.lineFragmentPadding = 0;

    _storySource = [UIButton buttonWithType:UIButtonTypeSystem];
    _storySource.titleLabel.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightMedium, UIContentSizeCategoryExtraLarge);
    [_storySource setTitleColor:SGRAccent() forState:UIControlStateNormal];
    [_storySource addTarget:self action:@selector(openStorySource) forControlEvents:UIControlEventTouchUpInside];

    _storyBack = [self storyArrow:@"chevron.left" label:@"Previous story" action:@selector(previousStory)];
    _storyNext = [self storyArrow:@"chevron.right" label:@"Next story" action:@selector(nextStory)];
    _storyMore = [self storyArrow:@"ellipsis" label:@"More of the story" action:@selector(toggleStory)];
    _storyCount = SGRTrackLabel(@"", SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRTertiary());
    _storyCount.textAlignment = NSTextAlignmentCenter;

    UIStackView *arrows = [[UIStackView alloc] initWithArrangedSubviews:@[_storyBack, _storyCount, _storyNext, _storyMore]];
    arrows.axis = UILayoutConstraintAxisHorizontal;
    arrows.spacing = 8;
    arrows.alignment = UIStackViewAlignmentCenter;

    UIStackView *box = [[UIStackView alloc] initWithArrangedSubviews:@[_storyText, _storySource, arrows]];
    box.axis = UILayoutConstraintAxisVertical;
    box.spacing = 8;
    _storyBox = [self card:box inset:UIEdgeInsetsMake(12, 12, 12, 12)];
    [self add:_storyBox after:0];
    [self showStory];
}

- (void)showStory {
    [self restory:_story open:_storyOpen];
}

- (void)restory:(NSUInteger)index open:(BOOL)open {
    if (!_info.stories.count) return;
    _story = MIN(index, _info.stories.count - 1);
    _storyOpen = open;
    SGTrackInfoStory *story = _info.stories[_story];
    _storyText.text = story.text ?: @"";
    _storyText.textContainer.maximumNumberOfLines = open ? 0 : 4;
    _storyText.textContainer.lineBreakMode = NSLineBreakByTruncatingTail;
    [_storySource setTitle:story.sourceName.length ? [NSString stringWithFormat:@"Source: %@", story.sourceName] : nil forState:UIControlStateNormal];
    _storySource.hidden = !story.sourceURL;
    _storyCount.text = [NSString stringWithFormat:@"%lu of %lu", (unsigned long)(_story + 1), (unsigned long)_info.stories.count];
    _storyBack.enabled = _story > 0;
    _storyNext.enabled = _story + 1 < _info.stories.count;
    [_storyMore setImage:[UIImage systemImageNamed:open ? @"chevron.up" : @"ellipsis"] forState:UIControlStateNormal];
}

- (void)previousStory {
    if (_story == 0) return;
    [self restory:_story - 1 open:_storyOpen];
}

- (void)nextStory {
    if (_story + 1 >= _info.stories.count) return;
    [self restory:_story + 1 open:_storyOpen];
}

- (void)toggleStory {
    [self restory:_story open:!_storyOpen];
}

- (void)openStorySource {
    if (_story >= _info.stories.count) return;
    NSURL *url = _info.stories[_story].sourceURL;
    if (!url) return;
    if ([url.scheme isEqualToString:@"spotify"]) SGOpenSpotifyURI(url);
    else [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
}

- (void)addLineage {
    if (!_info.related.count) return;
    [self heading:@"Lineage" note:nil];
    NSMutableArray<UIView *> *rows = [NSMutableArray array];
    for (SGTrackInfoRelated *related in _info.related) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setTitle:[NSString stringWithFormat:@"%@ · %@", related.title ?: @"", related.artist ?: @""] forState:UIControlStateNormal];
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        button.titleLabel.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryExtraLarge);
        [button setTitleColor:SGRPrimary() forState:UIControlStateNormal];
        button.accessibilityHint = related.note;
        objc_setAssociatedObject(button, @selector(openURI:), related.uri, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [button addTarget:self action:@selector(followRelated:) forControlEvents:UIControlEventTouchUpInside];
        [rows addObject:button];
    }
    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:rows];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 8;
    [self add:[self card:column inset:UIEdgeInsetsMake(10, 12, 10, 12)] after:0];
}

- (void)followRelated:(UIButton *)button {
    NSString *uri = objc_getAssociatedObject(button, @selector(openURI:));
    [self openURI:uri];
}

- (void)addCredits {
    if (!_info.credits.count) return;
    [self heading:@"Credits" note:nil];
    NSMutableArray<UIView *> *rows = [NSMutableArray array];
    NSUInteger index = 0;
    for (SGTrackInfoPerson *person in _info.credits) {
        [rows addObject:[self row:person hairline:index + 1 < _info.credits.count inset:0 uri:person.uri]];
        index++;
    }
    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:rows];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 8;
    [self add:[self card:column inset:UIEdgeInsetsMake(10, 12, 10, 12)] after:0];
}

- (void)addRelease {
    NSMutableArray<UIView *> *rows = [NSMutableArray array];
    if (_info.released) {
        NSDateComponents *components = _info.released;
        NSString *date = components.day > 0 ? [NSString stringWithFormat:@"%ld-%02ld-%02ld", (long)components.year, (long)components.month, (long)components.day]
                                            : [NSString stringWithFormat:@"%ld", (long)components.year];
        [rows addObject:SGRTrackLabel(date, SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRSecondary())];
    }
    if (_info.label.length) [rows addObject:SGRTrackLabel(_info.label, SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRSecondary())];
    if (_info.copyright.length) [rows addObject:SGRTrackLabel(_info.copyright, SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRTertiary())];
    if (_info.isrc.length) {
        UIButton *copy = [UIButton buttonWithType:UIButtonTypeSystem];
        [copy setTitle:[NSString stringWithFormat:@"Copy ISRC · %@", _info.isrc] forState:UIControlStateNormal];
        copy.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        copy.titleLabel.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightMedium, UIContentSizeCategoryExtraLarge);
        [copy addTarget:self action:@selector(copyISRC:) forControlEvents:UIControlEventTouchUpInside];
        [rows addObject:copy];
    }
    if (!rows.count) return;
    [self heading:@"Release" note:nil];
    UIStackView *column = [[UIStackView alloc] initWithArrangedSubviews:rows];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 6;
    [self add:[self card:column inset:UIEdgeInsetsMake(10, 12, 10, 12)] after:0];
}

- (void)addNote:(NSString *)note gap:(double)gap {
    if (!note.length) return;
    [self add:SGRTrackLabel(note, SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraLarge), SGRTertiary()) after:gap];
}

- (void)rebuild {
    for (UIView *view in _column.arrangedSubviews) {
        [_column removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    if (!_info.loaded) {
        _failed = YES;
        [self addNote:@"Spotify didn't send this song's details. Try again in a moment." gap:8];
        return;
    }
    [self addHero];
    [self addReadout];
    [self addMap];
    [self addMood];
    [self addAbout];
    [self addLineage];
    [self addCredits];
    [self addRelease];
    [self addNote:_info.stories.count ? @"From Spotify's song data, the story from Genius. Moods and parts are Spotify's estimates."
                                      : @"From Spotify's song data. Moods and parts are Spotify's estimates." gap:6];
}

#pragma mark actions

- (void)movePlayhead {
    SPTPlayerState *state = SGPlayerState();
    if (_map) _map.position = state.position;
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)share:(id)sender {
    NSMutableArray *items = [NSMutableArray array];
    if (_info.title.length) [items addObject:_info.title];
    if (_info.uri.length) [items addObject:_info.uri];
    if (!items.count) return;
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:items applicationActivities:nil];
    share.popoverPresentationController.sourceView = self.view;
    share.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(self.view.bounds), CGRectGetMidY(self.view.bounds), 1, 1);
    [self presentViewController:share animated:YES completion:nil];
}

- (void)openURI:(NSString *)uri {
    if (!uri.length) return;
    NSURL *url = [NSURL URLWithString:uri];
    if (!url) return;
    [self dismissViewControllerAnimated:YES completion:^{
        SGOpenSpotifyURI(url);
    }];
}

- (void)copyISRC:(id)sender {
    if (!_info.isrc.length) return;
    UIPasteboard.generalPasteboard.string = _info.isrc;
    UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, @"ISRC copied");
}

- (void)titleHeld {
    UIAlertController *menu = [UIAlertController alertControllerWithTitle:_info.title message:_info.uri preferredStyle:UIAlertControllerStyleActionSheet];
    __weak SGRTrackInfoSheet *weakSelf = self;
    if (_info.uri.length) {
        [menu addAction:[UIAlertAction actionWithTitle:@"Copy song link" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            SGRTrackInfoSheet *strong = weakSelf;
            UIPasteboard.generalPasteboard.string = strong->_info.uri;
        }]];
    }
    if (_info.isrc.length) {
        [menu addAction:[UIAlertAction actionWithTitle:@"Copy ISRC" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            [weakSelf copyISRC:nil];
        }]];
    }
    [menu addAction:[UIAlertAction actionWithTitle:@"Share" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf share:nil];
    }]];
    [menu addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    menu.popoverPresentationController.sourceView = _barTitle;
    menu.popoverPresentationController.sourceRect = _barTitle.bounds;
    [self presentViewController:menu animated:YES completion:nil];
}

@end

#pragma mark - presenting it

void SGRTrackInfoPresent(void) {
    SPTPlayerState *state = SGPlayerState();
    if (!state.track) return;
    SGTrackInfo *info = [SGTrackInfo infoForTrack:state.track state:state];
    SGRTrackInfoSheet *sheet = [[SGRTrackInfoSheet alloc] initWithInfo:info];
    [SGTopController() presentViewController:sheet animated:YES completion:nil];
}
