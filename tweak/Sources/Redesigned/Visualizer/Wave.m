#import "Wave.h"
#import "Core/SGCore.h"

// The row last made, held weakly: the ticker has no ivars of its own in the dump, so the row it steps
// is found this way instead of being stored on it.
static __weak SGRWave *SGWaveCurrent;
static CFTimeInterval SGWaveStart;

@implementation SGRWave {
    UILabel *_label;
    CATextLayer *_numberText;
    double _time;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    SGWaveCurrent = self;
    _mode = 0;
    _scale = 1;
    _tall = 1;
    _row = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 320, 44)];
    _row.clipsToBounds = NO;

    _plate = [CALayer layer];
    _plate.cornerRadius = 10;
    _plate.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06].CGColor;
    [_row.layer addSublayer:_plate];

    _indicator = [[UIView alloc] initWithFrame:CGRectMake(8, 0, 6, 6)];
    _indicator.backgroundColor = UIColor.systemGreenColor;
    _indicator.layer.cornerRadius = 3;
    [_row addSubview:_indicator];

    _titleBox = [[UIView alloc] initWithFrame:CGRectMake(20, 0, 160, 44)];
    _label = [[UILabel alloc] initWithFrame:_titleBox.bounds];
    _label.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _label.textColor = UIColor.labelColor;
    _label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_titleBox addSubview:_label];
    [_row addSubview:_titleBox];

    _number = [CALayer layer];
    _numberText = [CATextLayer layer];
    _numberText.string = @"1";
    _numberText.fontSize = 10;
    _numberText.foregroundColor = UIColor.secondaryLabelColor.CGColor;
    _numberText.alignmentMode = kCAAlignmentCenter;
    _numberText.contentsScale = UIScreen.mainScreen.scale;
    [_number addSublayer:_numberText];
    [_row.layer addSublayer:_number];

    _bars = [CALayer layer];
    [_row.layer addSublayer:_bars];
    NSMutableArray *barLayers = [NSMutableArray array];
    for (int index = 0; index < 24; index++) {
        CALayer *bar = [CALayer layer];
        bar.cornerRadius = 1.5;
        bar.backgroundColor = UIColor.labelColor.CGColor;
        [_bars addSublayer:bar];
        [barLayers addObject:bar];
    }
    _barLayers = barLayers;

    _hider = [CALayer layer];
    _hider.backgroundColor = UIColor.systemBackgroundColor.CGColor;
    _hider.opacity = 0;
    [_row.layer addSublayer:_hider];

    if (!SGWaveStart) SGWaveStart = CACurrentMediaTime();
    return self;
}

- (void)dealloc {
    if (SGWaveCurrent == self) SGWaveCurrent = nil;
    _barLayers = nil;
    _row = nil;
}

- (void)setText:(NSString *)text {
    _text = [text copy];
    _label.text = text;
}

- (void)setTrack:(NSString *)track {
    _track = [track copy];
    for (CALayer *bar in _barLayers) bar.backgroundColor = UIColor.labelColor.CGColor;
}

- (void)setMode:(NSInteger)mode {
    _mode = mode;
    _indicator.backgroundColor = mode == 1 ? UIColor.systemGreenColor : UIColor.secondaryLabelColor;
}

- (void)setScale:(double)scale { _scale = MAX(scale, 0.2); [self layoutInWidth:self.row.bounds.size.width]; }
- (void)setTall:(double)tall { _tall = MAX(tall, 0.2); [self layoutInWidth:self.row.bounds.size.width]; }

- (void)layoutInWidth:(CGFloat)width {
    if (width < 40) width = 320;
    CGFloat height = 44 * _tall;
    _row.frame = CGRectMake(_row.frame.origin.x, _row.frame.origin.y, width, height);
    _plate.frame = _row.bounds;
    _indicator.frame = CGRectMake(8, (height - 6) / 2, 6, 6);
    CGFloat titleWidth = MIN(180, width * 0.42);
    _titleBox.frame = CGRectMake(20, 0, titleWidth, height);
    _label.frame = _titleBox.bounds;
    _number.frame = CGRectMake(8, height - 14, 12, 10);
    _numberText.frame = _number.bounds;
    _bars.frame = CGRectMake(CGRectGetMaxX(_titleBox.frame) + 8, 8, MAX(20, width - CGRectGetMaxX(_titleBox.frame) - 24), height - 16);
    CGFloat step = _bars.bounds.size.width / MAX(1, _barLayers.count);
    for (NSUInteger index = 0; index < _barLayers.count; index++) {
        _barLayers[index].frame = CGRectMake(index * step, _bars.bounds.size.height - 3, MAX(1.5, step - 2), 3);
    }
    _hider.frame = _row.bounds;
}

- (void)step:(double)time level:(float)level {
    _time = time;
    CGFloat height = _bars.bounds.size.height;
    for (NSUInteger index = 0; index < _barLayers.count; index++) {
        double phase = time * (2.2 + 0.12 * index) + index * 0.5;
        float sway = (float)(0.5 + 0.5 * sin(phase)) * (0.35f + level);
        CGFloat barHeight = MAX(3, MIN(height, height * sway * _scale));
        CALayer *bar = _barLayers[index];
        CGRect frame = bar.frame;
        frame.origin.y = height - barHeight;
        frame.size.height = barHeight;
        // An explicit animation would stack; the frame is set straight and the layer's own
        // presentation interpolates nothing, so the row moves at the display link's rate.
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        bar.frame = frame;
        [CATransaction commit];
    }
    _indicator.alpha = 0.6 + 0.4 * sin(time * 2);
}
@end

@implementation SGRWaveTicker
- (void)tick:(CADisplayLink *)link {
    SGRWave *wave = SGWaveCurrent;
    if (!wave) return;
    double time = link.timestamp - SGWaveStart;
    SPTPlayerState *state = SGPlayerState();
    float level = state.isPlaying ? 0.6f : 0.25f;
    [wave step:time level:level];
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    SGRWave *wave = SGWaveCurrent;
    if (!wave) return;
    wave.track = SGURIString(state.track.URI);
    wave.mode = state.isPaused ? 0 : 1;
}
@end
