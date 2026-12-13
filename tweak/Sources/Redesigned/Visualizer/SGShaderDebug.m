#import "SGShaderDebug.h"
#import "Core/SGCore.h"

@implementation SGShaderDebugHUD {
    UIVisualEffectView *_glass;
    UIView *_dot;
    UILabel *_title, *_stats;
    UIButton *_pause, *_stop;
    BOOL _open;
    NSUInteger _openSerial;
    double _top;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
    _glass.layer.cornerRadius = 14;
    _glass.layer.cornerCurve = kCACornerCurveContinuous;
    _glass.clipsToBounds = YES;
    _glass.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_glass];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(toggle)];
    [_glass.contentView addGestureRecognizer:tap];

    _dot = [UIView new];
    _dot.backgroundColor = UIColor.systemGreenColor;
    _dot.layer.cornerRadius = 3;
    _dot.translatesAutoresizingMaskIntoConstraints = NO;
    [_glass.contentView addSubview:_dot];

    _title = [UILabel new];
    _title.text = @"Visualizer";
    _title.font = [UIFont monospacedSystemFontOfSize:10 weight:UIFontWeightMedium];
    _title.translatesAutoresizingMaskIntoConstraints = NO;
    [_glass.contentView addSubview:_title];

    _stats = [UILabel new];
    _stats.font = [UIFont monospacedSystemFontOfSize:9 weight:UIFontWeightRegular];
    _stats.textColor = UIColor.secondaryLabelColor;
    _stats.numberOfLines = 0;
    _stats.translatesAutoresizingMaskIntoConstraints = NO;
    [_glass.contentView addSubview:_stats];

    _pause = [UIButton buttonWithType:UIButtonTypeSystem];
    [_pause setImage:[UIImage systemImageNamed:@"pause.fill"] forState:UIControlStateNormal];
    [_pause addTarget:self action:@selector(togglePause) forControlEvents:UIControlEventTouchUpInside];
    _pause.translatesAutoresizingMaskIntoConstraints = NO;
    [_glass.contentView addSubview:_pause];

    _stop = [UIButton buttonWithType:UIButtonTypeSystem];
    [_stop setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    [_stop addTarget:self action:@selector(toggle) forControlEvents:UIControlEventTouchUpInside];
    _stop.translatesAutoresizingMaskIntoConstraints = NO;
    [_glass.contentView addSubview:_stop];

    [NSLayoutConstraint activateConstraints:@[
        [_glass.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_glass.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_glass.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_glass.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
        [_dot.leadingAnchor constraintEqualToAnchor:_glass.contentView.leadingAnchor constant:10],
        [_dot.centerYAnchor constraintEqualToAnchor:_title.centerYAnchor],
        [_dot.widthAnchor constraintEqualToConstant:6],
        [_dot.heightAnchor constraintEqualToConstant:6],
        [_title.topAnchor constraintEqualToAnchor:_glass.contentView.topAnchor constant:7],
        [_title.leadingAnchor constraintEqualToAnchor:_dot.trailingAnchor constant:6],
        [_stop.trailingAnchor constraintEqualToAnchor:_glass.contentView.trailingAnchor constant:-8],
        [_stop.centerYAnchor constraintEqualToAnchor:_title.centerYAnchor],
        [_pause.trailingAnchor constraintEqualToAnchor:_stop.leadingAnchor constant:-4],
        [_pause.centerYAnchor constraintEqualToAnchor:_title.centerYAnchor],
        [_stats.topAnchor constraintEqualToAnchor:_title.bottomAnchor constant:1],
        [_stats.leadingAnchor constraintEqualToAnchor:_title.leadingAnchor],
        [_stats.trailingAnchor constraintEqualToAnchor:_pause.leadingAnchor constant:-6],
        [_stats.bottomAnchor constraintEqualToAnchor:_glass.contentView.bottomAnchor constant:-6],
    ]];
    _top = 8;
    [self refresh];
    return self;
}

- (void)dealloc { _view = nil; }

- (void)setTop:(double)top { _top = top; [self place]; }
- (double)top { return _top; }

- (void)refresh { _stats.text = _view ? [_view debugReport] : @"no view"; }

- (void)toggle {
    _open = !_open;
    _openSerial++;
    _stats.hidden = !_open;
    _pause.hidden = !_open;
    _stop.hidden = !_open;
    [self refresh];
}

- (void)togglePause {
    if (!_view) return;
    _view.holding = !_view.holding;
    [_pause setImage:[UIImage systemImageNamed:_view.holding ? @"play.fill" : @"pause.fill"] forState:UIControlStateNormal];
}

- (void)keepOpen {
    if (!_open) [self toggle];
}

- (double)pillWidth { return _open ? MAX(self.bounds.size.width, 200) : 108; }

- (void)place {
    self.frame = CGRectMake(self.frame.origin.x, _top, self.frame.size.width, self.frame.size.height);
}
@end

@implementation SGShaderDebugStage {
    SGVisualizerView *_visualizer;
    UIVisualEffectView *_close;
    NSTimer *_timer;
    MPMediaItemArtwork *_artwork;
    SGShaderDebugHUD *_hud;
}

- (instancetype)init {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    self.modalPresentationStyle = UIModalPresentationFullScreen;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    _visualizer = [[SGVisualizerView alloc] initWithFrame:self.view.bounds];
    _visualizer.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _visualizer.accent = UIColor.systemGreenColor;
    if (self.shader.length) _visualizer.shader = self.shader;
    [self.view addSubview:_visualizer];

    _close = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemUltraThinMaterialDark]];
    _close.layer.cornerRadius = 16;
    _close.clipsToBounds = YES;
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:@"chevron.down"] forState:UIControlStateNormal];
    [button addTarget:self action:@selector(close) forControlEvents:UIControlEventTouchUpInside];
    button.translatesAutoresizingMaskIntoConstraints = NO;
    [_close.contentView addSubview:button];
    _close.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_close];
    _hud = [[SGShaderDebugHUD alloc] initWithFrame:CGRectMake(0, 0, 220, 48)];
    _hud.view = _visualizer;
    _hud.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_hud];

    [NSLayoutConstraint activateConstraints:@[
        [button.widthAnchor constraintEqualToConstant:44],
        [button.heightAnchor constraintEqualToConstant:44],
        [button.centerXAnchor constraintEqualToAnchor:_close.contentView.centerXAnchor],
        [button.centerYAnchor constraintEqualToAnchor:_close.contentView.centerYAnchor],
        [_close.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [_close.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [_close.widthAnchor constraintEqualToConstant:44],
        [_close.heightAnchor constraintEqualToConstant:44],
        [_hud.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:8],
        [_hud.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [_hud.widthAnchor constraintEqualToConstant:220],
        [_hud.heightAnchor constraintEqualToConstant:48],
    ]];
}

- (void)dealloc {
    [_timer invalidate];
    _timer = nil;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _visualizer.frame = self.view.bounds;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    _visualizer.running = YES;
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(update) userInfo:nil repeats:YES];
    [self followCover];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    _visualizer.running = NO;
    [_timer invalidate];
    _timer = nil;
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)followCover {
    // The cover is Spotify's now playing artwork, when the system has it.
    MPMediaItemArtwork *artwork = MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo[MPMediaItemPropertyArtwork];
    if (![artwork isKindOfClass:MPMediaItemArtwork.class] || artwork == _artwork) return;
    _artwork = artwork;
    UIImage *image = [artwork imageWithSize:CGSizeMake(512, 512)];
    if (image) _visualizer.cover = image;
}

- (void)update {
    [_hud refresh];
    [self followCover];
}
@end

@implementation SGShaderDebugStreamDelegate {
    NSUInteger _received;
}

- (NSUInteger)received { return _received; }

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
    didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))completion {
    SGLog(@"shader image %@: %@", task.originalRequest.URL.lastPathComponent, response);
    if (completion) completion(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    _received += data.length;
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    SGLog(@"shader image %@: %lu bytes%@", task.originalRequest.URL.lastPathComponent, (unsigned long)_received,
          error ? [@": " stringByAppendingString:error.localizedDescription] : @"");
}
@end
