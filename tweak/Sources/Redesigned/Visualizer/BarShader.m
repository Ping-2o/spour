#import "BarShader.h"
#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Visualizer/Visualizer.h"
#import <QuartzCore/QuartzCore.h>

@implementation SGRBarShader {
    id<SGRBarShaderSource> _source;
    SGVisualizerView *_behind, *_glass, *_front;
    NSArray<UIView *> *_layerViews;
    SGRBarPiece _pieces[32];
    SGRBarMoment _moment;
    double _overflow, _idleRate;
    BOOL _playing, _wasHidden, _moving;
    CGRect _seen[9];
    double _movedAt, _pausedAt, _touchedAt, _eventAt, _flipAt, _tabAt, _pressAt, _morphAt;
    float _flips, _tabFrom, _tabTo, _tabChanges, _pressElement, _presses, _held, _morphTarget, _morphChanges;
    BOOL _shows, _resting, _covered, _preview, _hostTouchesOnly;
    NSString *_identifier;
    NSUInteger _layers;
    UIImage *_cover;
    void (^_becameReady)(void);
    BOOL _readyTold;
    id _shaderObserver;
}

+ (instancetype)shaderWithSource:(id<SGRBarShaderSource>)source identifier:(NSString *)identifier {
    return [[self alloc] initWithSource:source identifier:identifier];
}

- (instancetype)initWithSource:(id<SGRBarShaderSource>)source identifier:(NSString *)identifier {
    if (!(self = [super init])) return nil;
    _source = source;
    _identifier = [identifier copy] ?: @"bar";
    _layers = 3;
    _overflow = 0.5;
    _idleRate = 30;
    _shows = SGRBarShaderAllowed();
    _preview = SGFlag(SGRKeyBarShaderDemo, NO);
    _moment.tabCount = 5;
    _moment.islandCount = 1;
    _moment.litTab = 0;

    _behind = [[SGVisualizerView alloc] initWithFrame:CGRectZero];
    _glass = [[SGVisualizerView alloc] initWithFrame:CGRectZero];
    _front = [[SGVisualizerView alloc] initWithFrame:CGRectZero];
    _layerViews = @[_behind, _glass, _front];
    __weak typeof(self) weak = self;
    _front.becameReady = ^{
        SGRBarShader *strong = weak;
        if (!strong || strong->_readyTold) return;
        strong->_readyTold = YES;
        if (strong->_becameReady) strong->_becameReady();
    };
    [self setShows:_shows];
    [self setCover:nil];
    [self update];
    _shaderObserver = [NSNotificationCenter.defaultCenter addObserverForName:SGRBarShaderDidChangeNotification
        object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        [weak update];
    }];
    SGAddPlayerStateObserver(self);
    return self;
}

- (void)dealloc {
    if (_shaderObserver) [NSNotificationCenter.defaultCenter removeObserver:_shaderObserver];
    for (SGVisualizerView *view in _layerViews) view.running = NO;
    _becameReady = nil;
}

- (NSString *)identifier { return _identifier; }
- (NSUInteger)layers { return _layers; }
- (UIView *)behindView { return _behind; }
- (UIView *)glassView { return _glass; }
- (UIView *)frontView { return _front; }
- (BOOL)shows { return _shows; }
- (BOOL)resting { return _resting; }
- (BOOL)covered { return _covered; }
- (BOOL)preview { return _preview; }
- (UIImage *)cover { return _cover; }
- (BOOL)hostTouchesOnly { return _hostTouchesOnly; }
- (void)setHostTouchesOnly:(BOOL)only { _hostTouchesOnly = only; }
- (void (^)(void))becameReady { return _becameReady; }
- (void)setBecameReady:(void (^)(void))block { _becameReady = [block copy]; }

- (void)setCover:(UIImage *)cover {
    _cover = cover;
    for (SGVisualizerView *view in _layerViews) view.cover = cover;
}

- (void)setPreviewDemo:(BOOL)demo {
    for (SGVisualizerView *view in _layerViews) view.demo = demo;
}

- (void)setPreview:(BOOL)preview {
    _preview = preview;
    [self updateRunning];
}

- (void)setShows:(BOOL)shows {
    _shows = shows;
    [self updateRunning];
}

- (void)setResting:(BOOL)resting {
    _resting = resting;
    [self updateRunning];
}

- (void)setCovered:(BOOL)covered {
    _covered = covered;
    [self updateRunning];
}

- (void)updateRunning {
    BOOL running = (_shows && !_resting && !_covered) || _preview;
    for (SGVisualizerView *view in _layerViews) view.running = running;
}

- (void)accentChanged {
    // The bar owns the accent; the shader views take the system green until the bar hands one over.
    UIColor *accent = UIColor.systemGreenColor;
    for (SGVisualizerView *view in _layerViews) view.accent = accent;
}

- (void)powerChanged {
    BOOL holding = NSProcessInfo.processInfo.isLowPowerModeEnabled && !SGVisualizerIgnoreHeat();
    for (SGVisualizerView *view in _layerViews) view.holding = holding;
    _pausedAt = holding ? CACurrentMediaTime() : 0;
}

- (void)placeInHost:(UIView *)host barTop:(double)barTop {
    if (!host) return;
    CGRect bounds = host.bounds;
    _behind.frame = bounds;
    _glass.frame = CGRectMake(0, barTop, bounds.size.width, MAX(0, bounds.size.height - barTop));
    _front.frame = bounds;
    _behind.autoresizingMask = _glass.autoresizingMask = _front.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    for (SGVisualizerView *view in _layerViews) [view fillLayout:0];
}

- (void)noteTabFrom:(NSInteger)from to:(NSInteger)to {
    double now = CACurrentMediaTime();
    _tabFrom = (float)from;
    _tabTo = (float)to;
    _tabChanges++;
    _flipAt = now;
    _tabAt = now;
    _flips = 0;
    _moment.litTab = to;
    NSInteger count = MAX(_moment.tabCount, 1);
    CGFloat width = _front.bounds.size.width / count;
    for (NSInteger index = 0; index < 9; index++) {
        _seen[index] = CGRectMake(index * width, 0, width, _front.bounds.size.height);
    }
}

- (void)wakeForEvent { _eventAt = CACurrentMediaTime(); [self wake]; }
- (void)eventEnded { _eventAt = 0; }

- (void)notePress:(NSInteger)element down:(BOOL)down {
    _pressAt = CACurrentMediaTime();
    _pressElement = (float)element;
    if (down) { _presses++; _held = 1; }
    else { _held = 0; }
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    // SPTPlayerState is Spotify's, loaded at runtime: naming the class as a literal would make the
    // tweak link against it, so it is looked up and the state is checked only when it is there.
    Class stateClass = NSClassFromString(@"SPTPlayerState");
    if (!stateClass || ![state isKindOfClass:stateClass]) return;
    _playing = state.isPlaying;
    _moment.hasTrack = state.track != nil;
    _moment.liked = NO;   // the bar knows the like; the player's state does not carry it
    [self update];
}

- (void)wake {
    _movedAt = CACurrentMediaTime();
    _moving = YES;
    [self updateRunning];
}

- (void)stand {
    _moving = NO;
    _resting = YES;
    [self updateRunning];
}

- (void)update {
    double now = CACurrentMediaTime();
    _moment.contracted = _resting ? 1 : 0;
    _moment.handOff = _covered ? 1 : 0;
    _moment.shown = _shows ? 1 : 0;
    _moment.morphTarget = _morphTarget;
    _moment.tabCount = MAX(_moment.tabCount, 1);
    _moment.islandCount = MAX(_moment.islandCount, 0);

    // The bar's shader is one of Chroma's five, by name; SGRBarShaderID falls back to Waveform
    // (and logs why) when the stored one is gone.
    NSString *shader = SGRBarShaderID();
    for (SGVisualizerView *view in _layerViews) {
        view.shader = shader;
        view.lyricsCovered = _covered;
    }
    if (now - _morphAt > 0.4) { _morphAt = now; _morphChanges++; }
    if (now - _movedAt > _idleRate) _moving = NO;
}

- (void)fill:(SGRBarPiece *)pieces in:(id)context {
    NSInteger count = MIN(MAX(_moment.tabCount, 1), 9);
    CGFloat width = _front.bounds.size.width / count;
    CGFloat height = _front.bounds.size.height;
    NSInteger written = 0;
    for (NSInteger index = 0; index < count && written < 32; index++) {
        CGRect rect = _seen[index].size.width > 0 ? _seen[index] : CGRectMake(index * width, 0, width, height);
        SGRBarPiece piece = { rect, 18, 1, index == _moment.litTab ? 1 : 0 };
        _pieces[written] = piece;
        if (pieces) pieces[written] = piece;
        written++;
    }
    if (written < 32) {
        SGRBarPiece island = { CGRectMake((_front.bounds.size.width - 120) / 2, 6, 120, MAX(0, height - 12)), 24, 1, 1 };
        _pieces[written] = island;
        if (pieces) pieces[written] = island;
        written++;
    }
    if (written < 32) {
        SGRBarPiece overflow = { CGRectMake(_front.bounds.size.width - 56, 6, 44, MAX(0, height - 12)), 14, (float)_overflow, 0 };
        _pieces[written] = overflow;
        if (pieces) pieces[written] = overflow;
    }
}

- (void)fillBlock:(SGRBarBlock *)block in:(id)context {
    if (!block) return;
    SGRBarPiece pieces[32] = {0};
    [self fill:pieces in:context];
    NSInteger count = 0;
    for (NSInteger index = 0; index < 32; index++) if (pieces[index].rect.size.width > 0) count++;
    block->count = (int32_t)count;
    block->time = (float)(CACurrentMediaTime() - _movedAt);
    block->level = _playing ? 0.6f : 0.2f;
    block->morph = _moment.morphTarget;
    // Row 0: each piece as x, y, width, height (21 pieces fit the 85 columns).
    for (NSInteger index = 0; index < MIN(count, 21); index++) {
        block->rows[0][index * 4 + 0] = (float)pieces[index].rect.origin.x;
        block->rows[0][index * 4 + 1] = (float)pieces[index].rect.origin.y;
        block->rows[0][index * 4 + 2] = (float)pieces[index].rect.size.width;
        block->rows[0][index * 4 + 3] = (float)pieces[index].rect.size.height;
    }
    // Row 1: the moment.
    block->rows[1][0] = _moment.contracted;
    block->rows[1][1] = _moment.handOff;
    block->rows[1][2] = _moment.shown;
    block->rows[1][3] = (float)_moment.litTab;
    block->rows[1][4] = (float)_moment.tabCount;
    block->rows[1][5] = _moment.hasTrack ? 1 : 0;
    // Row 2: the counters the shader can ease.
    block->rows[2][0] = (float)_tabChanges;
    block->rows[2][1] = (float)_presses;
    block->rows[2][2] = (float)_morphChanges;
    block->rows[2][3] = _held;
}
@end
