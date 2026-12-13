#import "SGRShaderStills.h"
#import "Shared/Visualizer/Visualizer.h"
#import "Shared/Visualizer/VisualizerView.h"
#import "Core/SGCore.h"

@implementation SGRShaderStillTaker {
    UIView *_host;
    void (^_got)(SGShaderInfo *, UIImage *);
    NSMutableArray<SGShaderInfo *> *_queue;
    NSMutableSet<NSString *> *_asked;
    SGVisualizerView *_view;
    SGShaderInfo *_drawing;
    NSUInteger _turn;
    BOOL _paused;
}

- (instancetype)initWithHost:(UIView *)host got:(void (^)(SGShaderInfo *, UIImage *))got {
    if (!(self = [super init])) return nil;
    _host = host;
    _got = [got copy];
    _queue = [NSMutableArray array];
    _asked = [NSMutableSet set];
    return self;
}

- (void)dealloc {
    _view.running = NO;
    [_view removeFromSuperview];
    _view = nil;
    _got = nil;
}

- (void)want:(SGShaderInfo *)info {
    if (!info.identifier.length) return;
    [_queue addObject:info];
    [self drawNext];
}

- (void)fromCloud:(SGShaderInfo *)info {
    // A cloud shader has no local source until the store downloads it; the taker names it and gives
    // no picture rather than drawing something that is not it.
    if (!info.identifier.length) return;
    if (!info.heldSource.length) {
        [_asked addObject:info.identifier];
        [self gave:info image:nil];
        return;
    }
    [self want:info];
}

- (void)queue:(NSArray<SGShaderInfo *> *)infos {
    for (SGShaderInfo *info in infos) [self want:info];
}

- (void)pause { _paused = YES; }
- (void)resume { _paused = NO; [self drawNext]; }
- (void)park { _view.running = NO; }

- (void)drawNext {
    if (_paused || _drawing || !_queue.count) return;
    SGShaderInfo *info = _queue.firstObject;
    [_queue removeObjectAtIndex:0];
    if ([_asked containsObject:info.identifier]) { [self drawNext]; return; }
    [_asked addObject:info.identifier];
    if (!_host) { [self gave:info image:nil]; return; }
    if (!_view) {
        _view = [[SGVisualizerView alloc] initWithFrame:_host.bounds];
        _view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _view.userInteractionEnabled = NO;
        [_host addSubview:_view];
    }
    _drawing = info;
    _turn++;
    __weak typeof(self) weak = self;
    NSUInteger turn = _turn;
    _view.becameReady = ^{ [weak took:info turn:turn]; };
    _view.shader = info.heldSource ?: info.identifier;
    _view.demo = YES;
    [_view setDemoTitle:info.name ?: info.identifier artist:info.author ?: @"" album:nil duration:180];
    _view.accent = UIColor.systemGreenColor;
    _view.running = YES;
}

- (void)took:(SGShaderInfo *)info turn:(NSUInteger)turn {
    if (turn != _turn || info != _drawing) return;
    // The renderer calls this from the command buffer's completion, off the main thread; the
    // snapshot reads UIKit's screen and waits on the GPU, so it happens on the main one.
    dispatch_async(dispatch_get_main_queue(), ^{
        if (turn != self->_turn || info != self->_drawing) return;
        UIImage *image = [self->_view snapshot];
        [self gave:info image:image];
    });
}

- (void)gave:(SGShaderInfo *)info image:(UIImage *)image {
    if (_got) _got(info, image);
    if (info == _drawing) _drawing = nil;
    _view.becameReady = nil;
    _view.running = NO;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [self drawNext];
    });
}

@end

@implementation SGRShaderStripWatch
- (instancetype)initWithStrip:(SGTileStrip *)strip {
    if (!(self = [super initWithFrame:strip.bounds])) return nil;
    _strip = strip;
    __weak typeof(self) weak = self;
    _taker = [[SGRShaderStillTaker alloc] initWithHost:self got:^(SGShaderInfo *info, UIImage *image) {
        SGRShaderStripWatch *strong = weak;
        if (!strong || !image) return;
        for (SGTileButton *tile in strong.strip.tiles) {
            if (![tile.tile.title isEqualToString:info.identifier]) continue;
            UIImageView *still = [[UIImageView alloc] initWithImage:image];
            still.frame = tile.holder.bounds;
            still.contentMode = UIViewContentModeScaleAspectFill;
            still.clipsToBounds = YES;
            still.layer.cornerRadius = MIN(tile.holder.bounds.size.width, tile.holder.bounds.size.height) / 2;
            [tile.holder addSubview:still];
            if (strong.shown) strong.shown(tile, image);
        }
    }];
    return self;
}

- (void)dealloc { [_taker park]; }

- (void)changed {
    NSMutableArray<SGShaderInfo *> *infos = [NSMutableArray array];
    for (SGTileButton *tile in _strip.tiles) {
        NSDictionary *manifest = @{ @"identifier": tile.tile.title ?: @"", @"name": tile.tile.title ?: @"" };
        SGShaderInfo *info = [SGShaderInfo infoWithDictionary:manifest];
        if (info) [infos addObject:info];
    }
    [_taker queue:infos];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [_taker resume]; else [_taker park];
}
@end
