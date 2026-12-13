// Web player: the phone preview (SGWebPlayerPreview.h).
#import "SGWebPlayerPreview.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/WebPlayer/SGWebPlayerState.h"
#import "Shared/WebPlayer/WebPlayer.h"

@implementation SGWebPlayerPreview {
    UIView *_holder, *_window, *_bar, *_url, *_page, *_live, *_off;
    NSArray<UIView *> *_lights, *_fluid, *_past, *_next, *_transport, *_corner;
    UIImageView *_lock;
    UILabel *_host, *_title, *_artist, *_elapsed, *_remaining, *_sung, *_singing;
    UILabel *_offTitle, *_offText, *_mark;
    UIView *_logo, *_fill, *_shade, *_now, *_track, *_trackFill, *_lyrics, *_controls;
    UIView *_art;
    UILabel *_artFace;
    CAGradientLayer *_lyricsMask, *_sweep;
    BOOL _isLive, _controlled, _upNext, _paused, _asked, _readPending, _turning;
    NSInteger _layout, _lyricsSize;
    NSUInteger _readGeneration;
    double _position, _duration;
    UIImageView *_coverView;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = NO;
    _layout = SGWebPlayerLayout();
    _lyricsSize = SGWebPlayerLyricsSize();
    [self buildPhone];
    [self buildLive];
    [self buildOff];
    [self showState:SGWebPlayerRunning()];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [self pauseTurning:YES];
}

- (UILabel *)label:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    return label;
}

- (void)buildPhone {
    _holder = [UIView new];
    _holder.backgroundColor = [UIColor colorWithWhite:1 alpha:0.04];
    _holder.layer.cornerRadius = 34;
    _holder.layer.cornerCurve = kCACornerCurveContinuous;
    _holder.layer.borderWidth = 1;
    _holder.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor;
    [self addSubview:_holder];

    _window = [UIView new];
    _window.backgroundColor = SGRNeutralField();
    _window.layer.cornerRadius = 28;
    _window.layer.cornerCurve = kCACornerCurveContinuous;
    _window.clipsToBounds = YES;
    [_holder addSubview:_window];

    _bar = [UIView new];
    [_window addSubview:_bar];
    _lock = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"lock.fill"]];
    _lock.tintColor = SGRTertiary();
    _lock.contentMode = UIViewContentModeScaleAspectFit;
    _host = [self label:@"chroma.pw" size:10 weight:UIFontWeightMedium color:SGRSecondary()];
    _mark = [self label:@"live" size:9 weight:UIFontWeightSemibold color:SGRTertiary()];
    _mark.textAlignment = NSTextAlignmentRight;
    for (UIView *view in @[_lock, _host, _mark]) [_bar addSubview:view];

    _url = [UIView new];
    _url.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    _url.layer.cornerRadius = 8;
    [_window addSubview:_url];

    _page = [UIView new];
    [_window addSubview:_page];

    // The little lights of the phone's edge, drawn once and never moved.
    NSMutableArray *lights = [NSMutableArray array];
    for (NSInteger i = 0; i < 2; i++) {
        UIView *light = [UIView new];
        light.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
        light.layer.cornerRadius = 1.5;
        [_holder addSubview:light];
        [lights addObject:light];
    }
    _lights = lights;
}

- (void)buildLive {
    _live = [UIView new];
    [_page addSubview:_live];

    _art = [UIView new];
    _art.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    _art.layer.cornerRadius = 10;
    _art.layer.cornerCurve = kCACornerCurveContinuous;
    _art.clipsToBounds = YES;
    _artFace = [self label:@"S" size:28 weight:UIFontWeightBold color:[UIColor colorWithWhite:1 alpha:0.85]];
    _artFace.textAlignment = NSTextAlignmentCenter;
    [_art addSubview:_artFace];
    [_live addSubview:_art];

    _title = [self label:@"Nothing playing" size:13 weight:UIFontWeightSemibold color:SGRPrimary()];
    _artist = [self label:@"" size:10 weight:UIFontWeightRegular color:SGRSecondary()];
    for (UILabel *label in @[_title, _artist]) [_live addSubview:label];

    _lyrics = [UIView new];
    _lyrics.clipsToBounds = YES;
    [_live addSubview:_lyrics];
    _sung = [self label:@"" size:12 weight:UIFontWeightSemibold color:SGRPrimary()];
    _singing = [self label:@"" size:11 weight:UIFontWeightRegular color:SGRTertiary()];
    _sung.numberOfLines = 2;
    _singing.numberOfLines = 2;
    [_lyrics addSubview:_sung];
    [_lyrics addSubview:_singing];

    _lyricsMask = [CAGradientLayer layer];
    _lyricsMask.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor];
    _lyricsMask.startPoint = CGPointMake(0.5, 0);
    _lyricsMask.endPoint = CGPointMake(0.5, 1);
    _lyrics.layer.mask = _lyricsMask;

    _sweep = [CAGradientLayer layer];
    _sweep.colors = @[(id)UIColor.clearColor.CGColor,
                      (id)[SGRPrimary() colorWithAlphaComponent:0.28].CGColor,
                      (id)UIColor.clearColor.CGColor];
    _sweep.startPoint = CGPointMake(0, 0.5);
    _sweep.endPoint = CGPointMake(1, 0.5);
    _sweep.frame = CGRectMake(-120, 0, 120, 40);
    [_lyrics.layer addSublayer:_sweep];

    _now = [UIView new];
    [_live addSubview:_now];
    _track = [UIView new];
    _track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
    _track.layer.cornerRadius = 1.5;
    _trackFill = [UIView new];
    _trackFill.backgroundColor = SGRPrimary();
    _trackFill.layer.cornerRadius = 1.5;
    [_track addSubview:_trackFill];
    [_now addSubview:_track];
    _elapsed = [self label:@"0:00" size:8 weight:UIFontWeightRegular color:SGRTertiary()];
    _elapsed.font = SGRMonospacedDigitsFont(_elapsed.font);
    _remaining = [self label:@"-0:00" size:8 weight:UIFontWeightRegular color:SGRTertiary()];
    _remaining.font = SGRMonospacedDigitsFont(_remaining.font);
    _remaining.textAlignment = NSTextAlignmentRight;
    [_now addSubview:_elapsed];
    [_now addSubview:_remaining];

    _controls = [UIView new];
    [_live addSubview:_controls];
    NSMutableArray *transport = [NSMutableArray array];
    for (NSString *symbol in @[@"backward.fill", @"play.fill", @"forward.fill"]) {
        UIImageView *control = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
        control.tintColor = SGRPrimary();
        control.contentMode = UIViewContentModeScaleAspectFit;
        [_controls addSubview:control];
        [transport addObject:control];
    }
    _transport = transport;

    // The soft shapes behind the page: two blurred discs, the artwork's colour when it has one.
    NSMutableArray *fluid = [NSMutableArray array];
    for (NSInteger i = 0; i < 2; i++) {
        UIView *disc = [UIView new];
        disc.backgroundColor = [SGRAccent() colorWithAlphaComponent:0.22];
        disc.layer.cornerRadius = 40;
        disc.layer.compositingFilter = @"plusLighter";
        [_window insertSubview:disc atIndex:0];
        [fluid addObject:disc];
    }
    _fluid = fluid;

    _fill = [UIView new];
    _fill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.03];
    [_window insertSubview:_fill atIndex:0];
    _shade = [UIView new];
    [_window insertSubview:_shade atIndex:1];
}

- (void)buildOff {
    _off = [UIView new];
    [_page addSubview:_off];
    _offTitle = [self label:@"This Web Player isn't live" size:12 weight:UIFontWeightSemibold color:SGRPrimary()];
    _offTitle.numberOfLines = 2;
    _offTitle.textAlignment = NSTextAlignmentCenter;
    _offText = [self label:@"It was turned off on the phone. If it comes back on with the same link, this page follows." size:9 weight:UIFontWeightRegular color:SGRTertiary()];
    _offText.numberOfLines = 4;
    _offText.textAlignment = NSTextAlignmentCenter;
    [_off addSubview:_offTitle];
    [_off addSubview:_offText];
}

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    [self readSoon];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:)
            name:SGWebPlayerDidChangeNotification object:nil];
        [self readSoon];
    } else {
        [self pauseTurning:YES];
    }
}

- (void)changed:(NSNotification *)note {
    [self readSoon];
}

#pragma mark Reading the snapshot

- (void)readSoon {
    if (_readPending) return;
    _readPending = YES;
    NSUInteger generation = ++_readGeneration;
    __weak SGWebPlayerPreview *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        SGWebPlayerPreview *strongSelf = weakSelf;
        if (!strongSelf || generation != strongSelf->_readGeneration) return;
        strongSelf->_readPending = NO;
        [strongSelf read];
    });
}

- (BOOL)readLook {
    return _isLive;
}

- (void)read {
    SGWebPlayerSnapshot *snapshot = SGWebPlayerState();
    _asked = YES;
    _layout = self.layout;
    _lyricsSize = self.lyricsSize;
    _upNext = SGEnabled(SGKeyWebPlayerUpNext);
    _controlled = snapshot.controlled;
    _paused = snapshot.paused;
    _isLive = snapshot.live || SGWebPlayerRunning();

    _title.text = snapshot.title.length ? snapshot.title : @"Nothing playing";
    _artist.text = snapshot.artist;
    _sung.text = snapshot.line.length ? snapshot.line : @"Lyrics show here";
    _singing.text = snapshot.nextLine;
    _host.text = snapshot.mark.length ? snapshot.mark : SGWebPlayerHost();
    _mark.text = snapshot.live ? @"live" : @"off";
    _elapsed.text = [self time:snapshot.position];
    _remaining.text = [@"-" stringByAppendingString:[self time:snapshot.remaining]];
    _position = snapshot.position;
    _duration = snapshot.duration;
    _artFace.text = snapshot.artworkData ? @"" : [(_title.text ?: @"S") substringToIndex:1].uppercaseString;
    [self showState:_isLive];
    [self setNeedsLayout];
}

- (NSString *)time:(double)seconds {
    NSInteger total = MAX(0, (NSInteger)round(seconds));
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

- (void)showState:(BOOL)live {
    _isLive = live;
    _live.hidden = !live;
    _off.hidden = live;
    _mark.text = live ? @"live" : @"off";
    [self setNeedsLayout];
}

- (void)showCover:(UIImage *)cover {
    _artFace.hidden = cover != nil;
    [_coverView removeFromSuperview];
    _coverView = nil;
    if (!cover) return;
    _coverView = [[UIImageView alloc] initWithImage:cover];
    _coverView.contentMode = UIViewContentModeScaleAspectFill;
    _coverView.frame = _art.bounds;
    _coverView.layer.cornerRadius = 10;
    _coverView.clipsToBounds = YES;
    [_art addSubview:_coverView];
}

#pragma mark The light over the lyrics

- (void)turn {
    if (_turning) return;
    _turning = YES;
    CABasicAnimation *move = [CABasicAnimation animationWithKeyPath:@"position.x"];
    move.fromValue = @(-120);
    move.toValue = @(_lyrics.bounds.size.width + 120);
    move.duration = 4.2;
    move.repeatCount = HUGE_VALF;
    [_sweep addAnimation:move forKey:@"turn"];
}

- (void)pauseTurning:(BOOL)paused {
    if (paused == !_turning) return;
    if (paused) {
        _turning = NO;
        [_sweep removeAnimationForKey:@"turn"];
    } else {
        [self turn];
    }
}

- (void)setPinnedPaused:(BOOL)paused {
    [self pauseTurning:paused];
}

#pragma mark Layout

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    if (width < 1 || height < 1) return;
    _holder.frame = self.bounds;
    _window.frame = CGRectInset(self.bounds, 7, 7);
    CGFloat w = _window.bounds.size.width, h = _window.bounds.size.height;
    _lights[0].frame = CGRectMake(2, h * 0.22, 3, 26);
    _lights[1].frame = CGRectMake(2, h * 0.32, 3, 26);
    _fluid[0].frame = CGRectMake(-30, h * 0.55, 140, 140);
    _fluid[1].frame = CGRectMake(w - 90, h * 0.10, 120, 120);
    _fill.frame = _window.bounds;
    _shade.frame = _window.bounds;
    [self layoutHeader:12];
    _page.frame = CGRectMake(0, 40, w, h - 40);
    _live.frame = _page.bounds;
    _off.frame = _page.bounds;
    [self layoutLive:8];
    [self layoutOff:0];
}

- (void)layoutHeader:(CGFloat)top {
    CGFloat w = _window.bounds.size.width;
    _bar.frame = CGRectMake(12, top, w - 24, 14);
    _lock.frame = CGRectMake(0, 2, 9, 9);
    _host.frame = CGRectMake(13, 0, 110, 14);
    _mark.frame = CGRectMake(w - 70, 0, 58, 14);
    _url.frame = CGRectMake(12, top + 18, w - 24, 12);
}

- (void)layoutLive:(CGFloat)top {
    CGFloat w = _live.bounds.size.width, h = _live.bounds.size.height;
    BOOL beside = _layout == SGWebLayoutSideBySide;
    CGFloat art = beside ? MIN(w * 0.38, h * 0.34) : MIN(w * 0.46, h * 0.30);
    _art.frame = CGRectMake(14, top + 6, art, art);
    _artFace.frame = _art.bounds;
    CGFloat textX = beside ? CGRectGetMaxX(_art.frame) + 12 : 14;
    CGFloat textW = beside ? w - textX - 14 : w - 28;
    CGFloat textY = beside ? _art.frame.origin.y + 4 : CGRectGetMaxY(_art.frame) + 10;
    _title.frame = CGRectMake(textX, textY, textW, 17);
    _artist.frame = CGRectMake(textX, textY + 18, textW, 13);

    CGFloat lyricsY = beside ? CGRectGetMaxY(_artist.frame) + 12 : CGRectGetMaxY(_artist.frame) + 10;
    CGFloat lyricsH = MAX(34, h - lyricsY - 54);
    _lyrics.frame = CGRectMake(14, lyricsY, w - 28, lyricsH);
    CGFloat sung = _lyricsSize == SGWebLyricsSizeSmall ? 11 : _lyricsSize == SGWebLyricsSizeLarge ? 14 : 12;
    _sung.font = [UIFont systemFontOfSize:sung weight:UIFontWeightSemibold];
    _sung.frame = CGRectMake(0, 0, _lyrics.bounds.size.width, lyricsH * 0.55);
    _singing.frame = CGRectMake(0, lyricsH * 0.58, _lyrics.bounds.size.width, lyricsH * 0.42);
    _lyricsMask.frame = _lyrics.bounds;

    _now.frame = CGRectMake(14, h - 44, w - 28, 20);
    _track.frame = CGRectMake(0, 6, w - 28, 3);
    _trackFill.frame = CGRectMake(0, 0, _track.bounds.size.width *
        (_duration > 0 ? MIN(1, _position / _duration) : 0), 3);
    _elapsed.frame = CGRectMake(0, 12, 60, 9);
    _remaining.frame = CGRectMake(w - 28 - 60, 12, 60, 9);
    _sweep.frame = CGRectMake(-120, 0, 120, lyricsH);

    _controls.frame = CGRectMake(14, h - 26, w - 28, 16);
    CGFloat gap = (w - 28) / 3;
    for (NSInteger i = 0; i < _transport.count; i++) {
        _transport[i].frame = CGRectMake(gap * i + (gap - 12) / 2, 1, 12, 12);
    }
}

- (void)layoutOff:(CGFloat)top {
    CGFloat w = _off.bounds.size.width, h = _off.bounds.size.height;
    _offTitle.frame = CGRectMake(24, h * 0.30, w - 48, 34);
    _offText.frame = CGRectMake(24, h * 0.30 + 40, w - 48, 48);
}

@end
