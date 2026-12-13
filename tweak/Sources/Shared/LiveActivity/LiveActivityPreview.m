#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"
#import "LiveActivityPreview.h"

// The line the card would show now, nil when there is none.
static NSString *currentLine(void) {
    NSArray<SGKaraokeLine *> *lines = SGKaraokeLinesForTrack(SGKaraokePlayingTrack());
    if (lines && SGKaraokeLinesTiming(lines) == SGKaraokeTimingNone) lines = nil;
    NSInteger index = SGKaraokeLeadLine(lines, SGKaraokePositionMs());
    if (index < 0) return lines.count ? @"♪" : nil;
    return SGKaraokeLineText(lines[index]);
}

static NSString *lineAfter(void) {
    NSArray<SGKaraokeLine *> *lines = SGKaraokeLinesForTrack(SGKaraokePlayingTrack());
    if (lines && SGKaraokeLinesTiming(lines) == SGKaraokeTimingNone) lines = nil;
    NSInteger index = SGKaraokeLeadLine(lines, SGKaraokePositionMs());
    return index + 1 < (NSInteger)lines.count ? SGKaraokeLineText(lines[index + 1]) : @"";
}

@implementation SGLiveActivityLyricsRow

- (NSString *)subtitle {
    NSString *line = currentLine();
    if (line.length) return line;
    id<SPTPlayer> player = SGKaraokePlayer();
    SPTPlayerTrack *track = player.state.track;
    return track.trackTitle.length ? @"No lyrics yet" : @"Nothing playing";
}

@end

@interface SGLiveActivityPreview ()
@property (nonatomic) UIView *card;
@property (nonatomic) UILabel *titleLabel;
@property (nonatomic) UILabel *artistLabel;
@property (nonatomic) UILabel *lineLabel;
@property (nonatomic) UILabel *nextLabel;
@property (nonatomic) UIProgressView *progressView;
@property (nonatomic) NSTimer *timer;
@property (nonatomic) BOOL paused;
@end

// A square of the cover's colour, or a note when there is no cover to show.
@interface SGLiveActivityPreviewMark : UIView
@end

@implementation SGLiveActivityPreviewMark
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.layer.cornerRadius = 8;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    UIImageView *note = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note"]];
    note.tintColor = [UIColor colorWithWhite:1 alpha:0.6];
    note.contentMode = UIViewContentModeCenter;
    note.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:note];
    [NSLayoutConstraint activateConstraints:@[
        [note.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
        [note.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
    ]];
    return self;
}
@end

@implementation SGLiveActivityPreview

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth;

    _card = [UIView new];
    _card.backgroundColor = SGCardBackground();
    _card.layer.cornerRadius = 16;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.clipsToBounds = YES;
    [self addSubview:_card];

    _titleLabel = [self labelWithSize:15 weight:UIFontWeightSemibold color:UIColor.labelColor];
    _artistLabel = [self labelWithSize:12 weight:UIFontWeightRegular color:UIColor.secondaryLabelColor];
    _lineLabel = [self labelWithSize:15 weight:UIFontWeightBold color:UIColor.labelColor];
    _nextLabel = [self labelWithSize:12 weight:UIFontWeightSemibold color:UIColor.tertiaryLabelColor];
    _progressView = [UIProgressView new];
    _progressView.progressTintColor = SGGreen();
    [_card addSubview:_titleLabel];
    [_card addSubview:_artistLabel];
    [_card addSubview:_lineLabel];
    [_card addSubview:_nextLabel];
    [_card addSubview:_progressView];
    [self beat];
    return self;
}

- (UILabel *)labelWithSize:(CGFloat)size weight:(UIFontWeight)weight color:(UIColor *)color {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    return label;
}

- (void)dealloc {
    [_timer invalidate];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _card.frame = CGRectInset(self.bounds, 16, 8);
    CGFloat width = _card.bounds.size.width, height = _card.bounds.size.height;
    CGFloat x = 16, y = 12;
    _titleLabel.frame = CGRectMake(x, y, width - 32, 18);
    _artistLabel.frame = CGRectMake(x, y + 18, width - 32, 15);
    _lineLabel.frame = CGRectMake(x, y + 40, width - 32, 20);
    _nextLabel.frame = CGRectMake(x, y + 60, width - 32, 15);
    _progressView.frame = CGRectMake(x, MIN(y + 82, height - 12), width - 32, 3);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !_paused) [self run];
    else [self rest];
}

- (void)setPinnedPaused:(BOOL)paused {
    _paused = paused;
    if (paused) [self rest];
    else [self run];
}

- (void)run {
    if (_timer) return;
    [self beat];
    __weak typeof(self) weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
        [weakSelf beat];
    }];
}

- (void)rest {
    [_timer invalidate];
    _timer = nil;
}

// Reads the player once and writes the card.
- (void)beat {
    id<SPTPlayer> player = SGKaraokePlayer();
    SPTPlayerState *state = player.state;
    SPTPlayerTrack *track = state.track;
    if (!track.trackTitle.length) {
        _titleLabel.text = @"Nothing playing";
        _artistLabel.text = @"";
        _lineLabel.text = @"";
        _nextLabel.text = @"";
        _progressView.progress = 0;
        return;
    }
    _titleLabel.text = track.trackTitle;
    _artistLabel.text = track.artistName;
    _lineLabel.text = currentLine();
    _nextLabel.text = lineAfter();
    double duration = state.duration;
    _progressView.progress = duration > 0 ? (float)MAX(0, MIN(1, state.position / duration)) : 0;
}

- (void)show {
    [self beat];
}

@end
