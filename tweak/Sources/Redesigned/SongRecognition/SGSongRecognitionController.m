#import <QuartzCore/QuartzCore.h>
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Navigation/Links.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/SongRecognition/SGSongCandidate.h"
#import "Shared/SongRecognition/SGSongFind.h"
#import "Shared/SongRecognition/SGSongListener.h"
#import "Shared/SongRecognition/SGSongMatch.h"
#import "Shared/SongRecognition/SGSongPlayback.h"
#import "Shared/SongRecognition/SGSongRecorder.h"
#import "Shared/SongRecognition/SGSongSync.h"
#import "Shared/SongRecognition/SGWaveSync.h"
#import "Shared/SongRecognition/SongRecognition.h"
#import "SGSongLyricsView.h"
#import "SGSongRecognitionController.h"
#import "SGOrbLight.h"

static const NSInteger kBars = 48;

@implementation SGSongRecognitionController {
    SGSongListener *_listener;
    SGSongMatch *_match;
    SGSongSync *_sync;
    SGWaveSync *_wave;
    SGSongFind *_find;
    SGSongRecorder *_recorder;
    SGSongPlayback *_playback;
    NSInteger _phase;
    BOOL _asking;
    BOOL _resolved;
    BOOL _played;
    BOOL _liked;
    BOOL _autoSync;
    BOOL _syncShown;
    BOOL _deaf;
    BOOL _following;
    UIView *_wash, *_waves, *_core, *_halo;
    SGOrbLight *_pool, *_spark, *_glint;
    NSArray<CAShapeLayer *> *_rings;
    NSArray<UIView *> *_barViews;
    UIImageView *_cover;
    UILabel *_status, *_time, *_title, *_artist, *_elapsed, *_total;
    UIButton *_close, *_action, *_play, *_like, *_open, *_history, *_syncButton;
    SGSongLyricsView *_lyrics;
    CADisplayLink *_link;
    float _level, _shownLevel, _bands[6], _shownBands[6];
    double _ringPhase, _sparkPhase, _scale, _scaleVelocity, _glintPhase;
    float _haloShown, _bass, _highs, _energy, _beat;
    UIView *_source;
    BOOL _closed, _leaving, _cameBack, _saved;
    NSTimeInterval _shownAt;
}

- (instancetype)initWithSource:(UIView *)source {
    self = [super initWithNibName:nil bundle:nil];
    if (!self) return nil;
    _source = source;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.modalPresentationStyle = UIModalPresentationFullScreen;
    return self;
}

- (BOOL)cameBack { return _cameBack; }
- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }
- (void)adoptZoom { }
- (CGRect)zoomRect {
    if (!_source || !_source.window) return self.view.bounds;
    return [_source convertRect:_source.bounds toView:self.view];
}

#pragma mark - life

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    _scale = 1;

    _wash = [UIView new];
    _wash.userInteractionEnabled = NO;
    CAGradientLayer *washLayer = [CAGradientLayer layer];
    washLayer.type = kCAGradientLayerRadial;
    washLayer.colors = @[(id)[UIColor colorWithRed:0.35 green:0.12 blue:0.55 alpha:0.45].CGColor,
                         (id)UIColor.blackColor.CGColor];
    washLayer.locations = @[@0, @1];
    [_wash.layer addSublayer:washLayer];
    [self.view addSubview:_wash];

    _waves = [UIView new];
    _waves.userInteractionEnabled = NO;
    NSMutableArray *bars = [NSMutableArray array];
    for (NSInteger i = 0; i < kBars; i++) {
        UIView *bar = [UIView new];
        bar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.35];
        bar.layer.cornerRadius = 1.5;
        [_waves addSubview:bar];
        [bars addObject:bar];
    }
    _barViews = bars;
    [self.view addSubview:_waves];

    _core = [UIView new];
    _core.backgroundColor = [UIColor colorWithWhite:1 alpha:0.05];
    _core.layer.cornerRadius = 90;
    _core.layer.borderWidth = 1;
    _core.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.18].CGColor;
    _core.clipsToBounds = NO;
    [self.view addSubview:_core];

    NSMutableArray *rings = [NSMutableArray array];
    for (NSInteger i = 0; i < 3; i++) {
        CAShapeLayer *ring = [CAShapeLayer layer];
        ring.fillColor = UIColor.clearColor.CGColor;
        ring.strokeColor = [UIColor colorWithWhite:1 alpha:0.12 - i * 0.03].CGColor;
        ring.lineWidth = 1;
        [_core.layer addSublayer:ring];
        [rings addObject:ring];
    }
    _rings = rings;

    _pool = [[SGOrbLight alloc] initWithFrame:CGRectMake(0, 0, 220, 220)];
    _pool.center = CGPointMake(90, 90);
    [_core addSubview:_pool];
    _spark = [[SGOrbLight alloc] initWithFrame:CGRectMake(0, 0, 110, 110)];
    _spark.center = CGPointMake(90, 90);
    [_core addSubview:_spark];
    _glint = [[SGOrbLight alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
    [_core addSubview:_glint];

    _halo = [UIView new];
    _halo.userInteractionEnabled = NO;
    _halo.layer.cornerRadius = 4;
    _halo.backgroundColor = [UIColor colorWithWhite:1 alpha:0.5];
    [self.view addSubview:_halo];

    _status = [self label:22 weight:UIFontWeightSemibold color:UIColor.whiteColor];
    _status.text = @"Listening for music…";
    _status.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_status];

    _title = [self label:26 weight:UIFontWeightBold color:UIColor.whiteColor];
    _title.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_title];
    _artist = [self label:17 weight:UIFontWeightMedium color:[UIColor colorWithWhite:1 alpha:0.65]];
    _artist.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_artist];

    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = 14;
    _cover.hidden = YES;
    [self.view addSubview:_cover];

    _time = [self label:14 weight:UIFontWeightMedium color:[UIColor colorWithWhite:1 alpha:0.5]];
    _time.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_time];
    _elapsed = [self label:12 weight:UIFontWeightRegular color:[UIColor colorWithWhite:1 alpha:0.45]];
    _total = [self label:12 weight:UIFontWeightRegular color:[UIColor colorWithWhite:1 alpha:0.45]];
    _total.textAlignment = NSTextAlignmentRight;
    [self.view addSubview:_elapsed];
    [self.view addSubview:_total];

    _lyrics = [[SGSongLyricsView alloc] initWithFrame:CGRectZero];
    [self.view addSubview:_lyrics];
    [_lyrics setNote:@"The lyrics follow the music once a song is found."];

    _close = [self glyph:@"xmark"];
    [_close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_close];
    _history = [self glyph:@"clock.arrow.circlepath"];
    [_history addTarget:self action:@selector(historyTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_history];

    _action = [self glyph:@"waveform"];
    [_action addTarget:self action:@selector(actionTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_action];
    _play = [self glyph:@"play.fill"];
    [_play addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_play];
    _like = [self glyph:@"heart"];
    [_like addTarget:self action:@selector(likeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_like];
    _open = [self glyph:@"arrow.up.right"];
    [_open addTarget:self action:@selector(openTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_open];

    _syncButton = [UIButton buttonWithType:UIButtonTypeSystem];
    UIButtonConfiguration *config = [UIButtonConfiguration tintedButtonConfiguration];
    config.title = @"Sync Lyrics";
    config.image = [UIImage systemImageNamed:@"waveform.badge.magnifyingglass"];
    config.imagePadding = 6;
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.baseForegroundColor = UIColor.whiteColor;
    config.baseBackgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    _syncButton.configuration = config;
    _syncButton.hidden = YES;
    [_syncButton addTarget:self action:@selector(syncTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_syncButton];

    _wave = [SGWaveSync new];
    [self applyTone];
    [self listen];
}

- (UILabel *)label:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *label = [UILabel new];
    UIFont *font = [UIFont systemFontOfSize:size weight:weight];
    if (@available(iOS 13, *)) {
        UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
        if (descriptor) font = [UIFont fontWithDescriptor:descriptor size:size];
    }
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

- (UIButton *)glyph:(NSString *)name {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:name] forState:UIControlStateNormal];
    button.tintColor = UIColor.whiteColor;
    return button;
}

- (void)applyTone {
    _core.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.18].CGColor;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    [self startFrames];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    _shownAt = CACurrentMediaTime();
    [self morph];
    if (!SGSongRecognitionHasAsked()) {
        SGSongRecognitionSetAsked(YES);
    }
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self stopFollowing];
    [self stopAll];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (_leaving && self.closeAll) self.closeAll();
}

- (void)dismissViewControllerAnimated:(BOOL)flag completion:(void (^)(void))completion {
    _leaving = YES;
    _cameBack = YES;
    [super dismissViewControllerAnimated:flag completion:completion];
}

- (void)closeThen:(void (^)(void))then {
    [self closeTapped];
    if (then) then();
}

- (void)dealloc {
    [_link invalidate];
    [_listener stop];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    CGFloat width = bounds.size.width, height = bounds.size.height;
    _wash.frame = bounds;
    _wash.layer.sublayers.firstObject.frame = _wash.bounds;

    CGFloat orb = MIN(180, width * 0.5);
    _core.frame = CGRectMake((width - orb) / 2, height * 0.22, orb, orb);
    _core.layer.cornerRadius = orb / 2;
    _pool.center = CGPointMake(orb / 2, orb / 2);
    _spark.center = CGPointMake(orb / 2, orb / 2);
    for (NSUInteger i = 0; i < _rings.count; i++) {
        CAShapeLayer *ring = _rings[i];
        CGFloat inset = -14 - i * 18;
        ring.frame = CGRectInset(_core.bounds, inset, inset);
        ring.path = [UIBezierPath bezierPathWithOvalInRect:ring.bounds].CGPath;
    }
    _glint.center = CGPointMake(orb * 0.68, orb * 0.3);
    _halo.frame = CGRectMake(0, 0, 8, 8);

    _status.frame = CGRectMake(24, CGRectGetMaxY(_core.frame) + 18, width - 48, 30);
    _cover.frame = CGRectMake((width - 44) / 2, CGRectGetMaxY(_core.frame) - 8, 44, 44);
    _title.frame = CGRectMake(24, CGRectGetMaxY(_status.frame) + 6, width - 48, 34);
    _artist.frame = CGRectMake(24, CGRectGetMaxY(_title.frame), width - 48, 24);

    CGFloat barWidth = MIN(width - 80, 360);
    _waves.frame = CGRectMake((width - barWidth) / 2, CGRectGetMaxY(_artist.frame) + 8, barWidth, 36);
    CGFloat step = barWidth / kBars;
    for (NSInteger i = 0; i < kBars; i++) {
        _barViews[i].frame = CGRectMake(i * step, 16, MAX(1, step - 2), 4);
    }

    CGFloat syncY = CGRectGetMaxY(_waves.frame) + 10;
    _syncButton.frame = _syncShown ? CGRectMake((width - 140) / 2, syncY, 140, 34) : CGRectZero;
    _time.frame = CGRectMake(24, syncY + 8, width - 48, 20);
    _elapsed.frame = CGRectMake(24, CGRectGetMaxY(_time.frame), 60, 16);
    _total.frame = CGRectMake(width - 84, CGRectGetMaxY(_time.frame), 60, 16);

    CGFloat lyricsTop = CGRectGetMaxY(_time.frame) + (_syncShown ? 26 : 20);
    CGFloat buttons = 50;
    _lyrics.frame = CGRectMake(0, lyricsTop, width, MAX(0, height - lyricsTop - buttons - 40 - self.view.safeAreaInsets.bottom));
    if (_lyrics.hidden) _lyrics.frame = CGRectZero;

    CGFloat rowY = height - buttons - 24 - self.view.safeAreaInsets.bottom;
    CGFloat spread = MIN(width - 80, 380) / 4;
    CGFloat start = (width - spread * 4) / 2;
    _action.frame = CGRectMake(start, rowY, 44, 44);
    _play.frame = CGRectMake(start + spread, rowY, 44, 44);
    _like.frame = CGRectMake(start + spread * 2, rowY, 44, 44);
    _open.frame = CGRectMake(start + spread * 3, rowY, 44, 44);
    _close.frame = CGRectMake(20, 54 + self.view.safeAreaInsets.top, 36, 36);
    _history.frame = CGRectMake(width - 56, 54 + self.view.safeAreaInsets.top, 36, 36);
}

#pragma mark - listening

- (void)listen {
    _find = [SGSongFind new];
    _recorder = [[SGSongRecorder alloc] initForFind:_find];
    _listener = [SGSongListener new];
    _listener.recorder = _recorder;
    _listener.keepsListening = YES;
    __weak typeof(self) weakSelf = self;
    _listener.onLevel = ^(float level, NSArray<NSNumber *> *bands, float beat) {
        typeof(self) self = weakSelf;
        if (!self) return;
        self->_level = level;
        for (NSUInteger i = 0; i < MIN(6, bands.count); i++) self->_bands[i] = bands[i].floatValue;
        if (beat > 0) [self beat:beat];
    };
    _listener.onAsking = ^(BOOL asking) {
        typeof(self) self = weakSelf;
        self->_asking = asking;
        [self updateStatus];
    };
    _listener.onMatch = ^(SGSongMatch *match) {
        typeof(self) self = weakSelf;
        [self found:match];
    };
    _listener.onEnd = ^(SGSongListenerEnd end, NSString *problem) {
        typeof(self) self = weakSelf;
        [self ended:end];
        if (problem.length) {
            self->_status.text = problem;
            [self->_lyrics setNote:problem];
        }
    };
    _status.text = @"Listening for music…";
    [_listener start];
    _action.configuration = [UIButtonConfiguration plainButtonConfiguration];
    [_action setImage:[UIImage systemImageNamed:@"stop.fill"] forState:UIControlStateNormal];
}

- (void)actionTapped {
    if (_listener) {
        [self stopAll];
        [self ended:SGSongListenerEndNoMatch];
        return;
    }
    [self listen];
}

- (void)stopAll {
    [_listener stop];
    _listener = nil;
    [_link invalidate];
    _link = nil;
}

- (void)endAttempt:(SGSongFind *)find {
    if (!find) return;
    find.found = _match != nil;
    find.listened = _listener.elapsed;
    if (_match) {
        find.title = _match.title;
        find.artist = _match.artist;
        find.album = _match.album;
        find.spotifyTrack = _match.spotifyTrack;
        find.spotifyAlbum = _match.spotifyAlbum;
        find.matchedAt = _match.offset;
    }
    if (_recorder) {
        __weak typeof(self) weakSelf = self;
        [_recorder finish:^(SGSongFind *done) {
            typeof(self) self = weakSelf;
            if (done) SGSongRecognitionAddFind(done);
            self->_recorder = nil;
        }];
    } else {
        SGSongRecognitionAddFind(find);
    }
}

- (void)ended:(NSInteger)reason {
    if (_find && !_saved) {
        _saved = YES;
        _resolved = YES;
        [self endAttempt:_find];
    }
    _action.configuration = [UIButtonConfiguration plainButtonConfiguration];
    [_action setImage:[UIImage systemImageNamed:@"waveform"] forState:UIControlStateNormal];
}

- (void)updateStatus {
    if (_match) {
        _status.text = _asking ? @"Finding lyrics…" : @"Found";
    } else if (_asking) {
        _status.text = @"Still listening…";
    } else {
        _status.text = @"Listening for music…";
    }
}

- (void)found:(SGSongMatch *)match {
    _match = match;
    _resolved = YES;
    _title.text = match.title;
    _artist.text = match.artist;
    _cover.hidden = match.cover == nil;
    _open.enabled = YES;
    [self updateStatus];
    [self morph];
    if (SGSongRecognitionHaptics()) {
        UIImpactFeedbackGenerator *haptic = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [haptic impactOccurred];
    }
    if (match.cover) {
        NSString *identifier = _find.identifier;
        UIImageView *coverView = _cover;
        [[NSURLSession.sharedSession dataTaskWithURL:match.cover completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            UIImage *image = data.length ? [UIImage imageWithData:data] : nil;
            if (!image) return;
            NSURL *save = [SGSongRecognitionDirectory() URLByAppendingPathComponent:
                          [identifier stringByAppendingPathExtension:@"jpg"]];
            [data writeToURL:save atomically:YES];
            dispatch_async(dispatch_get_main_queue(), ^{ coverView.image = image; });
        }] resume];
    }
    if (SGSongRecognitionShowsLyrics()) [self askLyrics];
    if (SGSongRecognitionAutoPlays()) [self playTapped];
    if (SGSongRecognitionAutoSyncs()) [self startSync:nil];
}

- (void)askLyrics {
    if (!_match.spotifyTrack.length) {
        [_lyrics setNote:@"This song isn't on Spotify."];
        return;
    }
    NSString *trackID = [_match.spotifyTrack componentsSeparatedByString:@":"].lastObject;
    NSArray<SGKaraokeLine *> *lines = SGKaraokeLinesForTrack(trackID);
    if (!lines.count) {
        SGKaraokeRequestLyrics(trackID);
        [_lyrics setNote:@"Finding lyrics…"];
        return;
    }
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    NSMutableArray<NSNumber *> *starts = [NSMutableArray array];
    for (SGKaraokeLine *line in lines) {
        [texts addObject:SGKaraokeLineText(line)];
        [starts addObject:@(line.start / 1000.0)];
    }
    [self showLyrics:texts starts:starts];
}

- (void)showLyrics:(NSArray<NSString *> *)lines starts:(NSArray<NSNumber *> *)starts {
    [_lyrics setLines:lines starts:starts];
    [_lyrics setNote:lines.count ? [NSString stringWithFormat:@"%@ · %@", _match.title ?: @"", _match.artist ?: @""]
                                 : @"No synced lyrics for this song."];
    if (_sync && lines.count) {
        [_lyrics setPosition:[_sync positionAt:CACurrentMediaTime()] animated:NO];
    }
}

- (void)showLines:(NSArray<SGKaraokeLine *> *)lines {
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    NSMutableArray<NSNumber *> *starts = [NSMutableArray array];
    for (SGKaraokeLine *line in lines) {
        [texts addObject:SGKaraokeLineText(line)];
        [starts addObject:@(line.start / 1000.0)];
    }
    [self showLyrics:texts starts:starts];
}

- (void)lyricsImproved:(id)lyrics {
    if (_match) [self askLyrics];
}

#pragma mark - sync

- (void)startSync:(id)sender {
    if (!_match) return;
    _sync = [[SGSongSync alloc] initWithPosition:_match.offset at:CACurrentMediaTime() rate:1];
    _sync.askSeconds = 8;
    _sync.automatic = _autoSync;
    __weak typeof(self) weakSelf = self;
    _sync.ask = ^BOOL(double position, double seconds) {
        typeof(self) self = weakSelf;
        if (!self || self->_asking) return NO;
        [self->_listener resume];
        return YES;
    };
    _sync.synced = ^(double position) {
        typeof(self) self = weakSelf;
        [self->_lyrics setPosition:position animated:YES];
        [self synced:0];
    };
    [_lyrics setPosition:_match.offset animated:YES];
    [self dressSync:1];
    [self showSyncButton];
    _status.text = @"Syncing…";
    [self followSong];
}

- (void)syncTapped {
    if (_sync) {
        _autoSync = !_autoSync;
        _sync.automatic = _autoSync;
        [self dressSync:_autoSync ? 2 : 1];
        return;
    }
    [self startSync:nil];
}

- (void)dressSync:(NSInteger)look {
    _syncShown = YES;
    UIButtonConfiguration *config = _syncButton.configuration;
    config.title = look == 2 ? @"Syncing Automatically" : look == 1 ? @"Sync Lyrics" : @"Synced";
    config.image = [UIImage systemImageNamed:look == 2 ? @"waveform.badge.checkmark" : @"waveform.badge.magnifyingglass"];
    _syncButton.configuration = config;
    [self.view setNeedsLayout];
}

- (void)showSyncButton {
    _syncShown = YES;
    _syncButton.hidden = NO;
    [self.view setNeedsLayout];
}

- (void)hideSyncButton {
    _syncShown = NO;
    _syncButton.hidden = YES;
    [self.view setNeedsLayout];
}

- (void)synced:(NSInteger)reason {
    _status.text = @"Synced";
    [self dressSync:0];
}

- (void)tappedLine:(double)position {
    if (!_sync) [self startSync:nil];
    [_sync addTap:position at:CACurrentMediaTime()];
    [_lyrics setPosition:position animated:YES];
}

- (double)position {
    return _sync ? [_sync positionAt:CACurrentMediaTime()] : _match.livePosition;
}

- (void)followSong {
    _following = YES;
    _wave = _listener.waveSync;
    _wave.continuous = YES;
    __weak typeof(self) weakSelf = self;
    _wave.onEstimate = ^(double position, double confidence) {
        typeof(self) self = weakSelf;
        if (!self || !self->_following || confidence < 0.2) return;
        [self waveStep:(SGWaveFrame){ .position = position } at:CACurrentMediaTime()];
    };
    [_wave start];
}

- (void)stopFollowing { _following = NO; _wave.continuous = NO; [_wave stop]; }
- (void)pauseFollowing { _following = NO; }
- (void)resumeFollowing { _following = YES; }

- (void)waveStep:(SGWaveFrame)frame at:(double)time {
    [_sync addWave:frame at:time];
    [_sync tick:time];
    if (_sync) [_lyrics setPosition:[_sync positionAt:time] animated:YES];
}

- (void)rematch:(NSInteger)kind {
    if (!_match) return;
    [_listener ask:(SGShazamWindow){ MAX(0, _match.offset - 2), 8 }];
}

- (SGSongCandidate *)candidateIn:(NSArray *)candidates shift:(double *)shift {
    SGSongCandidate *best = nil;
    double bestOffset = -1;
    for (SGSongCandidate *candidate in candidates) {
        if (![candidate isKindOfClass:SGSongCandidate.class]) continue;
        if (candidate.offset > bestOffset) { best = candidate; bestOffset = candidate.offset; }
    }
    if (shift) *shift = best ? best.timeskew : 0;
    return best;
}

#pragma mark - frames

- (void)startFrames {
    [_link invalidate];
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(step:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)step:(CADisplayLink *)link {
    _ringPhase += 0.004;
    _sparkPhase += 0.01;
    _glintPhase += 0.02;
    _shownLevel += (_level - _shownLevel) * 0.15;
    for (NSUInteger i = 0; i < 6; i++) _shownBands[i] += (_bands[i] - _shownBands[i]) * 0.12;
    _scaleVelocity += (1 - _scale) * 0.06;
    _scaleVelocity *= 0.86;
    _scale += _scaleVelocity;
    _core.transform = CGAffineTransformMakeScale(_scale, _scale);
    _pool.transform = CGAffineTransformMakeRotation(_ringPhase);
    _spark.transform = CGAffineTransformMakeRotation(-_sparkPhase);
    _glint.alpha = 0.4 + 0.3 * sin(_glintPhase);
    for (NSInteger i = 0; i < kBars; i++) {
        float band = _shownBands[i % 6];
        float height = 4 + band * 28 * (0.4 + _shownLevel);
        UIView *bar = _barViews[i];
        CGRect frame = bar.frame;
        frame.origin.y = (CGRectGetHeight(_waves.bounds) - height) / 2;
        frame.size.height = height;
        bar.frame = frame;
    }
    for (CAShapeLayer *ring in _rings) {
        ring.strokeStart = fmod(_ringPhase * 2, 1);
        ring.strokeEnd = ring.strokeStart + 0.35;
    }
    [self moveHalo:CACurrentMediaTime() listening:_listener != nil still:NO];
    if (_sync) {
        [_sync tick:CACurrentMediaTime()];
        _time.text = [NSString stringWithFormat:@"%@ / %@", [self clock:[self position]],
                      [self clock:_match.durationMs / 1000.0]];
        _elapsed.text = [self clock:[self position]];
        _total.text = [self clock:_match.durationMs / 1000.0];
    }
}

- (NSString *)clock:(double)seconds {
    NSInteger total = (NSInteger)MAX(0, seconds);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

- (void)moveHalo:(double)time listening:(BOOL)listening still:(BOOL)still {
    CGFloat radius = CGRectGetWidth(_core.bounds) / 2 + 12;
    CGPoint center = _core.center;
    CGFloat angle = time * (listening ? 3 : 0.6);
    _halo.center = CGPointMake(center.x + cos(angle) * radius, center.y + sin(angle) * radius);
    _haloShown += ((listening && !still ? 0.8 : 0.2) - _haloShown) * 0.08;
    _halo.alpha = _haloShown;
}

- (void)beat:(float)beat {
    _beat = beat;
    _scaleVelocity += 0.08;
}

- (void)frame:(float)level {
    _level = level;
}

- (void)morph {
    _core.transform = CGAffineTransformMakeScale(0.6, 0.6);
    [UIView animateWithDuration:0.6 delay:0 usingSpringWithDamping:0.7 initialSpringVelocity:0.4 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self->_core.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)darken {
    [UIView animateWithDuration:0.3 animations:^{ self->_wash.alpha = 0.5; }];
}

- (void)findMotion:(id)motion { }
- (void)showMotion:(id)motion { }

#pragma mark - buttons

- (void)playTapped {
    if (!_find) return;
    if (!_playback) {
        _playback = [SGSongPlayback new];
        __weak typeof(self) weakSelf = self;
        _playback.onChange = ^{
            typeof(self) self = weakSelf;
            BOOL playing = self->_playback.playing;
            [self->_play setImage:[UIImage systemImageNamed:playing ? @"pause.fill" : @"play.fill"] forState:UIControlStateNormal];
        };
    }
    _played = [_playback toggle:_find];
    [_play setImage:[UIImage systemImageNamed:_played ? @"pause.fill" : @"play.fill"] forState:UIControlStateNormal];
}

- (void)likeTapped {
    if (!_match) return;
    _liked = !_liked;
    [_like setImage:[UIImage systemImageNamed:_liked ? @"heart.fill" : @"heart"] forState:UIControlStateNormal];
    // Liking goes through Spotify's own collection when the track is known; without a URI the
    // button only remembers the choice, which is what the metadata makes provable.
    if (_match.spotifyTrack.length) {
        SGOpenSpotifyURI([NSURL URLWithString:_match.spotifyTrack]);
    }
}

- (void)openTapped {
    if (_match.spotifyTrack.length) {
        SGOpenSpotifyURI([NSURL URLWithString:_match.spotifyTrack]);
        return;
    }
    NSString *query = [NSString stringWithFormat:@"%@ %@", _match.title ?: @"", _match.artist ?: @""];
    NSString *escaped = [query stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet];
    if (!escaped.length) return;
    SGOpenSpotifyURI([NSURL URLWithString:[@"spotify:search:" stringByAppendingString:escaped]]);
}

- (void)historyTapped {
    NSArray<SGSongFind *> *finds = SGSongRecognitionFinds();
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Previous Finds"
                                                                   message:finds.count ? nil : @"Songs you look for show up here, with a recording of each try."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    NSInteger shown = 0;
    for (SGSongFind *find in finds) {
        if (shown++ == 8) break;
        NSString *name = find.found ? [NSString stringWithFormat:@"%@ · %@", find.title, find.artist] : @"No Match";
        [sheet addAction:[UIAlertAction actionWithTitle:name style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            if (find.spotifyTrack.length) SGOpenSpotifyURI([NSURL URLWithString:find.spotifyTrack]);
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Close" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:sheet animated:YES completion:nil];
}

- (void)closeTapped {
    if (_leaving) return;
    _leaving = YES;
    [self ended:SGSongListenerEndNoMatch];
    [self stopAll];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)resolved:(BOOL)resolved unreached:(BOOL)unreached {
    _resolved = resolved;
}

- (void)tappedLine:(double)position animated:(BOOL)animated {
    [self tappedLine:position];
}

@end
