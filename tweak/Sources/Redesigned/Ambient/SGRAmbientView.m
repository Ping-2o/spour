#import "Redesigned/Ambient/SGRAmbientView.h"
#import "Redesigned/Ambient/SGRAmbientControls.h"
#import "Redesigned/Ambient/SGRAmbientSoundRow.h"
#import "Redesigned/Ambient/SGRAmbientMusicStrip.h"
#import "Redesigned/Ambient/SGRAmbientBar.h"
#import "Shared/Ambient/SGAmbientLibrary.h"
#import "Shared/Ambient/SGAmbientScene.h"
#import "Redesigned/Kit/SGRKit.h"

static NSString *SymbolForSound(NSString *soundID) {
    if ([soundID containsString:@"rain"]) return @"cloud.rain";
    if ([soundID containsString:@"thunder"]) return @"cloud.bolt";
    if ([soundID containsString:@"fire"]) return @"flame";
    if ([soundID containsString:@"ocean"] || [soundID containsString:@"sea"]) return @"water.waves";
    if ([soundID containsString:@"forest"] || [soundID containsString:@"meadow"]) return @"tree";
    if ([soundID containsString:@"cafe"]) return @"cup.and.saucer";
    if ([soundID containsString:@"train"]) return @"tram";
    if ([soundID containsString:@"wind"]) return @"wind";
    if ([soundID containsString:@"bells"] || [soundID containsString:@"clock"]) return @"bell";
    if ([soundID containsString:@"pages"]) return @"book";
    if ([soundID containsString:@"flight"]) return @"airplane";
    if ([soundID containsString:@"creek"]) return @"drop";
    if ([soundID containsString:@"murmur"]) return @"person.2";
    if ([soundID containsString:@"noise"]) return @"waveform";
    return @"waveform";
}

@interface SGRAmbientView () <UIGestureRecognizerDelegate, UIScrollViewDelegate>
@end

@implementation SGRAmbientView {
    UIView *_grabber;
    UIButton *_more;
    SGAmbientSceneView *_stage;
    UIView *_slide;
    UIView *_simplePage;
    UIView *_mixPage;
    UIView *_dots;
    UILabel *_title;
    UILabel *_line;
    NSMutableArray<UIView *> *_dotLayers;
    SGRAmbientRound *_mixButton;
    SGRAmbientRound *_spatial;
    SGRAmbientRound *_playButton;
    SGRAmbientRound *_timerButton;
    SGRAmbientRound *_levelButton;
    UILabel *_mixLine;
    UIScrollView *_presets;
    UIScrollView *_list;
    UIView *_grabArea;
    UIView *_volumeRow;
    UIButton *_mixDownload;
    UIView *_dock;
    UIView *_dockGlass;
    CAGradientLayer *_listMask;
    SGRAmbientMusicStrip *_strip;
    UISwipeGestureRecognizer *_swipe;
    BOOL _refreshQueued;
    BOOL _refreshing;
    SGAmbientHost _host;
    void (^_close)(void);
    BOOL _showing;
    BOOL _mixing;
    BOOL _leavesRoomForSwitch;
    SGRAmbientSlider *_masterSlider;
    SGRAmbientSegments *_levels;
    NSMutableArray<SGRAmbientSoundRow *> *_rows;
    NSMutableArray<SGRAmbientChip *> *_chips;
    NSString *_rowsScene;
}

- (instancetype)initWithHost:(SGAmbientHost)host {
    if (!(self = [self initWithFrame:CGRectZero])) return nil;
    _host = host;
    return self;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.blackColor;
    self.layer.cornerRadius = 28;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    self.clipsToBounds = YES;
    _dotLayers = [NSMutableArray array];
    _rows = [NSMutableArray array];
    _chips = [NSMutableArray array];
    [self buildTop];
    [self buildSimple];
    [self buildMix];
    _swipe = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)];
    _swipe.direction = UISwipeGestureRecognizerDirectionLeft;
    _swipe.delegate = self;
    [self addGestureRecognizer:_swipe];
    UISwipeGestureRecognizer *right = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swiped:)];
    right.direction = UISwipeGestureRecognizerDirectionRight;
    right.delegate = self;
    [self addGestureRecognizer:right];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(refreshSoon) name:SGAmbientDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(refreshSoon) name:SGAmbientLibraryDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(refreshSoon) name:SGRAmbientPlayerDidChangeNotification object:nil];
    SGRAmbientStartWatching();
    [self refresh];
    return self;
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

#pragma mark build

- (void)buildTop {
    _grabArea = [UIView new];
    [self addSubview:_grabArea];
    _grabber = [UIView new];
    _grabber.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.28];
    _grabber.layer.cornerRadius = 2.5;
    [_grabArea addSubview:_grabber];
    _title = [UILabel new];
    _title.font = SGRFont(UIFontTextStyleTitle2, UIFontWeightBold, UIContentSizeCategoryExtraExtraLarge);
    _title.textColor = SGRPrimary();
    _title.text = @"Ambient sounds";
    [self addSubview:_title];
    _more = [UIButton buttonWithType:UIButtonTypeSystem];
    [_more setImage:[UIImage systemImageNamed:@"ellipsis.circle.fill"] forState:UIControlStateNormal];
    _more.tintColor = SGRSecondary();
    _more.showsMenuAsPrimaryAction = YES;
    [self addSubview:_more];
    UIPanGestureRecognizer *pull = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pulled:)];
    [_grabArea addGestureRecognizer:pull];
    _dock = [UIView new];
    [self addSubview:_dock];
    _mixButton = [self dockButton:@"slider.horizontal.3" title:@"Mix" action:@selector(mixTapped)];
    _spatial = [self dockButton:@"headphones" title:@"Spatial" action:@selector(spatialTapped)];
    _timerButton = [self dockButton:@"timer" title:@"Timer" action:@selector(timerTapped)];
    _levelButton = [self dockButton:@"speaker.wave.2" title:@"Level" action:@selector(levelPicked)];
    _playButton = [self dockButton:@"play.fill" title:@"Play" action:@selector(playTapped)];
    [self rebuildMoreMenu];
}

- (void)dockDown:(UIControl *)control { control.alpha = 0.6; }
- (void)dockUp:(UIControl *)control { control.alpha = 1; }
- (void)showSlide { [self layoutSlide]; }

- (void)rebuildMoreMenu {
    __weak typeof(self) weak = self;
    UIAction *scenes = [UIAction actionWithTitle:@"Scenes" image:[UIImage systemImageNamed:@"square.grid.2x2"] identifier:nil handler:^(UIAction *action) { [weak scenesTapped]; }];
    UIAction *download = [UIAction actionWithTitle:@"Download sounds" image:[UIImage systemImageNamed:@"arrow.down.circle"] identifier:nil handler:^(UIAction *action) { [weak downloadTapped:nil]; }];
    UIAction *close = [UIAction actionWithTitle:@"Close" image:[UIImage systemImageNamed:@"xmark"] identifier:nil handler:^(UIAction *action) { [weak closeTapped]; }];
    _more.menu = [UIMenu menuWithChildren:@[scenes, download, close]];
}

- (SGRAmbientRound *)dockButton:(NSString *)symbol title:(NSString *)title action:(SEL)action {
    SGRAmbientRound *button = [[SGRAmbientRound alloc] initWithSide:46 symbol:symbol size:18 caption:title];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    [_dock addSubview:button];
    return button;
}

- (void)buildSimple {
    _slide = [UIView new];
    [self addSubview:_slide];
    _simplePage = [UIView new];
    [_slide addSubview:_simplePage];

    _stage = [[SGAmbientSceneView alloc] initWithRole:0];
    _stage.layer.cornerRadius = 20;
    _stage.layer.cornerCurve = kCACornerCurveContinuous;
    _stage.clipsToBounds = YES;
    [_simplePage addSubview:_stage];

    _line = [UILabel new];
    _line.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightMedium, UIContentSizeCategoryLarge);
    _line.textColor = SGRSecondary();
    [_simplePage addSubview:_line];

    _dots = [UIView new];
    [_simplePage addSubview:_dots];

    _presets = [UIScrollView new];
    _presets.showsHorizontalScrollIndicator = NO;
    [_simplePage addSubview:_presets];

    _list = [UIScrollView new];
    _list.showsVerticalScrollIndicator = NO;
    _list.delegate = self;
    _listMask = [CAGradientLayer layer];
    _listMask.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor];
    _list.layer.mask = _listMask;
    [_simplePage addSubview:_list];

    _volumeRow = [UIView new];
    UILabel *volumeLabel = [UILabel new];
    volumeLabel.text = @"Ambient volume";
    volumeLabel.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightMedium, UIContentSizeCategoryLarge);
    volumeLabel.textColor = SGRSecondary();
    volumeLabel.tag = 101;
    [_volumeRow addSubview:volumeLabel];
    SGRAmbientSlider *volume = [[SGRAmbientSlider alloc] initWithFrame:CGRectZero];
    volume.tag = 102;
    __weak typeof(self) weakSelf = self;
    volume.onChange = ^(float value) {
        SGRAmbientView *view = weakSelf;
        if (view && !view->_refreshing) [[SGAmbient shared] setAmbientVolume:value];
    };
    [_volumeRow addSubview:volume];
    [_simplePage addSubview:_volumeRow];

    _strip = [[SGRAmbientMusicStrip alloc] initWithFrame:CGRectZero];
    [_simplePage addSubview:_strip];

    _dockGlass = [UIView new];
    [_dock insertSubview:_dockGlass atIndex:0];
}

- (void)buildMix {
    _mixPage = [UIView new];
    _mixPage.hidden = YES;
    [_slide addSubview:_mixPage];
    _mixLine = [UILabel new];
    _mixLine.font = SGRFont(UIFontTextStyleHeadline, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge);
    _mixLine.textColor = SGRPrimary();
    [_mixPage addSubview:_mixLine];
    _masterSlider = [[SGRAmbientSlider alloc] initWithFrame:CGRectZero];
    __weak typeof(self) weakSelf = self;
    _masterSlider.onChange = ^(float value) {
        SGRAmbientView *view = weakSelf;
        if (view && !view->_refreshing) [[SGAmbient shared] setAmbientVolume:value];
    };
    [_mixPage addSubview:_masterSlider];
    _levels = [[SGRAmbientSegments alloc] initWithFrame:CGRectZero];
    _levels.items = @[@"Light", @"Medium", @"Heavy"];
    _levels.onPick = ^(NSInteger index) { [[SGAmbient shared] setLevel:(SGAmbientLevel)index]; };
    [_mixPage addSubview:_levels];
    _mixDownload = [UIButton buttonWithType:UIButtonTypeSystem];
    [_mixDownload setTitle:@"Download sounds" forState:UIControlStateNormal];
    _mixDownload.tintColor = SGRAccent();
    [_mixDownload addTarget:self action:@selector(downloadTapped:) forControlEvents:UIControlEventTouchUpInside];
    [_mixPage addSubview:_mixDownload];
}

#pragma mark values

- (SGAmbientHost)host { return _host; }
- (void)setHost:(SGAmbientHost)host { _host = host; }
- (void (^)(void))close { return _close; }
- (void)setClose:(void (^)(void))close { _close = [close copy]; }
- (BOOL)leavesRoomForSwitch { return _leavesRoomForSwitch; }
- (void)setLeavesRoomForSwitch:(BOOL)leavesRoomForSwitch { _leavesRoomForSwitch = leavesRoomForSwitch; [self setNeedsLayout]; }
- (BOOL)showing { return _showing; }
- (BOOL)isMixing { return _mixing; }

- (void)setShowing:(BOOL)showing {
    _showing = showing;
    _stage.hidden = !showing;
    [[SGAmbientScene shared] setPlaying:showing && [SGAmbient shared].playing];
    if (showing) [self refresh];
}

- (void)setMixing:(BOOL)mixing { [self setMixing:mixing animated:YES]; }

- (void)setMixing:(BOOL)mixing animated:(BOOL)animated {
    if (_mixing == mixing) return;
    _mixing = mixing;
    _simplePage.hidden = NO;
    _mixPage.hidden = NO;
    CGFloat width = _slide.bounds.size.width;
    CGFloat offset = mixing ? -width : width;
    void (^work)(void) = ^{
        self->_simplePage.transform = CGAffineTransformMakeTranslation(mixing ? -width : 0, 0);
        self->_mixPage.transform = CGAffineTransformMakeTranslation(mixing ? 0 : offset, 0);
        self->_simplePage.alpha = mixing ? 0 : 1;
        self->_mixPage.alpha = mixing ? 1 : 0;
    };
    void (^done)(BOOL) = ^(BOOL finished) {
        self->_simplePage.hidden = mixing;
        self->_mixPage.hidden = !mixing;
    };
    if (animated) [UIView animateWithDuration:0.3 animations:work completion:done];
    else { work(); done(YES); }
    [_mixButton setLit:mixing];
}

#pragma mark refresh

- (void)refreshSoon {
    if (_refreshQueued) return;
    _refreshQueued = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_refreshQueued = NO;
        [self refresh];
    });
}

- (void)refresh {
    if (_refreshing) return;
    _refreshing = YES;
    SGAmbient *ambient = [SGAmbient shared];
    SGAmbientCatalogScene *scene = nil;
    NSArray<SGAmbientCatalogScene *> *scenes = [SGAmbientLibrary shared].scenes;
    if (scenes.count) scene = scenes[MIN(MAX(0, ambient.scene), (NSInteger)scenes.count - 1)];
    _title.text = scene.name ?: @"Ambient sounds";
    _line.text = ambient.line;
    [_stage setNeedsLayout];
    [[SGAmbientScene shared] setMix:ambient.mix];
    [[SGAmbientScene shared] setPlaying:ambient.playing];
    [_playButton setSymbol:ambient.playing ? @"pause.fill" : @"play.fill"];
    _playButton.accessibilityLabel = ambient.playing ? @"Pause ambient" : @"Play ambient";
    _spatial.lit = ambient.spatial;
    _mixButton.lit = _mixing;
    _dockGlass = SGRGlassCapsuleInside(_dock, "SGRAmbientDock", CGSizeMake(_dock.bounds.size.width, _dock.bounds.size.height), NO);
    [(SGRAmbientSlider *)[_volumeRow viewWithTag:102] setValue:ambient.ambientVolume];
    _masterSlider.value = ambient.ambientVolume;
    _levels.picked = ambient.level;
    _strip.hidden = ![self showsStrip];
    _mixLine.text = ambient.title;
    if (![self chipsMatch]) [self rebuildChips];
    [self refreshRows];
    [self rebuildDots:scenes.count];
    [self refreshDots];
    [self refreshTimer];
    [self refreshDownload];
    [self setNeedsLayout];
    _refreshing = NO;
}

- (void)refreshTimer {
    NSDate *end = [SGAmbient shared].timerEnd;
    NSString *caption = @"Timer";
    if (end) {
        NSInteger minutes = (NSInteger)ceil([end timeIntervalSinceNow] / 60.0);
        caption = minutes >= 60 ? [NSString stringWithFormat:@"%ldh", (long)(minutes / 60)] : [NSString stringWithFormat:@"%ldm", (long)MAX(1, minutes)];
    }
    _timerButton.accessibilityLabel = caption;
    [self setDock:_timerButton title:caption color:end ? SGRAccent() : nil];
}

- (void)refreshDownload {
    SGAmbientCatalogScene *scene = [self currentScene];
    if (!scene) return;
    float progress = [[SGAmbientLibrary shared] progressForScene:scene];
    BOOL ready = [[SGAmbientLibrary shared] sceneReady:scene];
    [_mixDownload setTitle:ready ? @"Downloaded" : (progress > 0 ? [NSString stringWithFormat:@"Downloading %d%%", (int)lroundf(progress * 100)] : @"Download sounds") forState:UIControlStateNormal];
}

- (SGAmbientCatalogScene *)currentScene {
    NSArray *scenes = [SGAmbientLibrary shared].scenes;
    if (!scenes.count) return nil;
    return scenes[MIN(MAX(0, [SGAmbient shared].scene), (NSInteger)scenes.count - 1)];
}

- (BOOL)showsStrip { return SGPlayerState().track != nil; }
- (CGFloat)stripHeight { return [self showsStrip] ? 60 : 0; }

- (BOOL)chipsMatch { return _chips.count == [SGAmbientLibrary shared].scenes.count; }

- (void)rebuildChips {
    for (UIView *view in _presets.subviews) [view removeFromSuperview];
    [_chips removeAllObjects];
    CGFloat x = 0;
    for (SGAmbientCatalogScene *scene in [SGAmbientLibrary shared].scenes) {
        SGRAmbientChip *chip = [[SGRAmbientChip alloc] initWithFrame:CGRectZero];
        chip.name = scene.name;
        chip.index = _chips.count;
        chip.strip = _presets;
        __weak typeof(self) weak = self;
        NSInteger index = _chips.count;
        chip.onTap = ^{
            SGRAmbientView *view = weak;
            [view goScene:index];
        };
        CGSize size = [chip sizeThatFits:CGSizeMake(220, 30)];
        chip.frame = CGRectMake(x, 0, size.width, 30);
        x += size.width + 8;
        [_presets addSubview:chip];
        [_chips addObject:chip];
    }
    _presets.contentSize = CGSizeMake(x, 30);
}

- (void)refreshRows {
    SGAmbientCatalogScene *scene = [self currentScene];
    if (![scene.identifier isEqualToString:_rowsScene]) {
        _rowsScene = [scene.identifier copy];
        [self rebuildRows];
        return;
    }
    for (SGRAmbientSoundRow *row in _rows) {
        float value = [[SGAmbient shared] volumeOfSound:row.soundID];
        row.slider.value = value;
        row.on = value > 0.001;
    }
}

- (void)rebuildRows {
    for (UIView *view in _list.subviews) [view removeFromSuperview];
    [_rows removeAllObjects];
    SGAmbientCatalogScene *scene = [self currentScene];
    if (!scene) return;
    CGFloat y = 0;
    for (SGAmbientCatalogSound *sound in [SGAmbientLibrary shared].sounds) {
        NSNumber *volume = scene.volumes[sound.identifier];
        if (!volume && ![SGAmbient shared].volumes[sound.identifier]) continue;
        SGRAmbientSoundRow *row = [[SGRAmbientSoundRow alloc] initWithName:sound.name symbol:SymbolForSound(sound.identifier)];
        row.soundID = sound.identifier;
        float value = [[SGAmbient shared] volumeOfSound:sound.identifier];
        row.slider.value = value;
        row.on = value > 0.001;
        row.locked = !sound.bed && !sound.generated;
        __weak typeof(self) weak = self;
        row.onSlide = ^(float value) {
            SGRAmbientView *view = weak;
            if (!view || view->_refreshing) return;
            [[SGAmbient shared] setVolume:value ofSound:sound.identifier];
        };
        row.onToggle = ^(BOOL on) {
            SGRAmbientView *view = weak;
            if (!view || view->_refreshing) return;
            [[SGAmbient shared] toggleSound:sound.identifier];
        };
        row.frame = CGRectMake(0, y, _list.bounds.size.width, 46);
        [_list addSubview:row];
        [_rows addObject:row];
        y += 48;
    }
    _list.contentSize = CGSizeMake(_list.bounds.size.width, y);
}

- (void)rebuildDots:(NSInteger)count {
    if ((NSInteger)_dotLayers.count == count) return;
    for (UIView *dot in _dotLayers) [dot removeFromSuperview];
    [_dotLayers removeAllObjects];
    for (NSInteger i = 0; i < count; i++) {
        UIView *dot = [UIView new];
        dot.layer.cornerRadius = 3;
        dot.tag = i;
        dot.userInteractionEnabled = YES;
        [dot addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dotTapped:)]];
        [_dots addSubview:dot];
        [_dotLayers addObject:dot];
    }
}

- (void)refreshDots {
    NSInteger current = [SGAmbient shared].scene;
    for (NSInteger i = 0; i < (NSInteger)_dotLayers.count; i++) {
        _dotLayers[i].backgroundColor = i == current ? SGRPrimary() : [SGRPrimary() colorWithAlphaComponent:0.25];
    }
}

#pragma mark actions

- (void)playTapped { [[SGAmbient shared] togglePlaying]; }
- (void)levelPicked { [[SGAmbient shared] setLevel:([SGAmbient shared].level + 1) % 3]; }
- (void)timerTapped { [[SGAmbient shared] cycleTimer]; }
- (void)mixTapped { [self setMixing:!_mixing animated:YES]; }
- (void)scenesTapped { _presets.hidden = !_presets.hidden; }
- (void)spatialTapped { [[SGAmbient shared] setSpatial:![SGAmbient shared].spatial]; }

- (void)chipTapped:(SGRAmbientChip *)chip { [self goScene:chip.index]; }

- (void)rowToggled:(SGRAmbientSoundRow *)row { [[SGAmbient shared] toggleSound:row.soundID]; }
- (void)rowSlid:(SGRAmbientSoundRow *)row { [[SGAmbient shared] setVolume:row.slider.value ofSound:row.soundID]; }
- (void)volumeSlid:(SGRAmbientSlider *)slider { [[SGAmbient shared] setAmbientVolume:slider.value]; }

- (UIButton *)downloadButton { return _mixDownload; }

- (void)downloadTapped:(id)sender {
    SGAmbientCatalogScene *scene = [self currentScene];
    if (scene) [[SGAmbientLibrary shared] downloadScene:scene];
}

- (void)closeTapped {
    [_stage setHidden:YES];
    if (_close) _close();
}

- (void)goScene:(NSInteger)index {
    [[SGAmbient shared] selectScene:index];
    [self refresh];
}

- (void)slideTo:(NSInteger)page direction:(NSInteger)direction {
    [self setMixing:page != 0 animated:YES];
}

- (void)swiped:(UISwipeGestureRecognizer *)swipe {
    if (swipe.direction == UISwipeGestureRecognizerDirectionLeft) [self slideTo:1 direction:1];
    else [self slideTo:0 direction:-1];
}

- (void)dotTapped:(UITapGestureRecognizer *)tap {
    [self goScene:tap.view.tag];
}

- (void)pulled:(UIPanGestureRecognizer *)pan {
    CGFloat y = [pan translationInView:self].y;
    if (pan.state == UIGestureRecognizerStateChanged && y > 0) {
        self.transform = CGAffineTransformMakeTranslation(0, y * 0.4);
    } else if (pan.state == UIGestureRecognizerStateEnded) {
        self.transform = CGAffineTransformIdentity;
        if (y > 80) [self closeTapped];
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    if ([gesture isKindOfClass:UIPanGestureRecognizer.class]) {
        CGPoint velocity = [(UIPanGestureRecognizer *)gesture velocityInView:self];
        return fabs(velocity.y) > fabs(velocity.x);
    }
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other { return YES; }

- (BOOL)accessibilityPerformEscape { [self closeTapped]; return YES; }

- (void)setDock:(SGRAmbientRound *)button title:(NSString *)title color:(UIColor *)color {
    if (!button) return;
    (void)title;
    button.lit = color != nil;
}

#pragma mark layout

- (void)scrollViewDidScroll:(UIScrollView *)scrollView { [self layoutSlide]; }

- (void)layoutSlide {
    if (_mixing) return;
    CGFloat width = _slide.bounds.size.width, height = _slide.bounds.size.height;
    _simplePage.frame = CGRectMake(0, 0, width, height);
    _mixPage.frame = CGRectMake(0, 0, width, height);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self refresh];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    CGFloat top = self.safeAreaInsets.top + 6;
    _grabArea.frame = CGRectMake(0, top, width, 24);
    _grabber.frame = CGRectMake((width - 40) / 2, 8, 40, 5);
    _title.frame = CGRectMake(20, top + 24, width - 100, 34);
    _more.frame = CGRectMake(width - 52, top + 26, 32, 32);
    CGFloat dockHeight = 64;
    _dock.frame = CGRectMake(16, top + 64, width - 32, dockHeight);
    NSArray *rounds = @[_mixButton, _spatial, _timerButton, _levelButton, _playButton];
    CGFloat step = _dock.bounds.size.width / rounds.count;
    for (NSInteger i = 0; i < (NSInteger)rounds.count; i++) {
        SGRAmbientRound *round = rounds[i];
        CGSize size = [round sizeThatFits:CGSizeZero];
        round.frame = CGRectMake(step * i + (step - size.width) / 2, 0, size.width, size.height);
    }
    _stage.frame = CGRectMake(16, top + 136, width - 32, MIN(200, height * 0.26));
    _line.frame = CGRectMake(20, CGRectGetMaxY(_stage.frame) + 6, width - 40, 18);
    _dots.frame = CGRectMake(20, CGRectGetMaxY(_line.frame) + 6, width - 40, 8);
    CGFloat dotStep = 10;
    for (NSInteger i = 0; i < (NSInteger)_dotLayers.count; i++) _dotLayers[i].frame = CGRectMake(i * dotStep, 1, 6, 6);
    CGFloat slideTop = CGRectGetMaxY(_dots.frame) + 8;
    CGFloat stripHeight = [self stripHeight];
    CGFloat volumeHeight = 44;
    CGFloat listBottom = height - self.safeAreaInsets.bottom - stripHeight - volumeHeight - 12;
    _slide.frame = CGRectMake(0, slideTop, width, MAX(1, listBottom - slideTop));
    _simplePage.frame = CGRectMake(0, 0, _slide.bounds.size.width, _slide.bounds.size.height);
    _mixPage.frame = _simplePage.frame;
    _presets.frame = CGRectMake(16, 0, width - 32, 32);
    _list.frame = CGRectMake(16, 40, width - 32, MAX(1, _slide.bounds.size.height - 40));
    _listMask.frame = _list.bounds;
    _listMask.locations = @[@0, @0.86, @1];
    for (SGRAmbientSoundRow *row in _rows) {
        CGRect frame = row.frame;
        frame.size.width = _list.bounds.size.width;
        row.frame = frame;
    }
    _volumeRow.frame = CGRectMake(16, listBottom + 2, width - 32, volumeHeight);
    [_volumeRow viewWithTag:101].frame = CGRectMake(0, 0, 130, volumeHeight);
    [_volumeRow viewWithTag:102].frame = CGRectMake(138, 0, _volumeRow.bounds.size.width - 138, volumeHeight);
    _strip.frame = CGRectMake(16, height - self.safeAreaInsets.bottom - stripHeight - 4, width - 32, 56);
    _mixLine.frame = CGRectMake(20, 8, width - 40, 30);
    _masterSlider.frame = CGRectMake(20, 48, width - 40, 44);
    _levels.frame = CGRectMake(20, 100, width - 40, 34);
    _mixDownload.frame = CGRectMake(20, 146, width - 40, 44);
    [_stage setNeedsLayout];
}

@end

@implementation SGRAmbientSheet {
    SGRAmbientView *_ambient;
    SGAmbientHost _host;
}

- (instancetype)initWithHost:(SGAmbientHost)host {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _host = host;
    self.modalPresentationStyle = UIModalPresentationOverFullScreen;
    return self;
}

- (void)loadView {
    _ambient = [[SGRAmbientView alloc] initWithHost:_host];
    __weak typeof(self) weak = self;
    _ambient.close = ^{
        [weak dismissViewControllerAnimated:YES completion:^{ if (weak.onClose) weak.onClose(); }];
    };
    _ambient.leavesRoomForSwitch = _host == SGAmbientHostPlayer;
    self.view = _ambient;
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_ambient setShowing:YES];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_ambient setShowing:NO];
}

@end

static UIViewController *TopController(void) {
    UIWindow *window = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *candidate in ((UIWindowScene *)scene).windows) if (candidate.isKeyWindow) window = candidate;
    }
    UIViewController *controller = window.rootViewController;
    while (controller.presentedViewController) controller = controller.presentedViewController;
    return controller;
}

void SGRAmbientPresent(SGAmbientHost host) {
    UIViewController *top = TopController();
    if (!top) return;
    [top presentViewController:[[SGRAmbientSheet alloc] initWithHost:host] animated:YES completion:nil];
}
