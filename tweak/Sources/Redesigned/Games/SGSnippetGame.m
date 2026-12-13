// Snippet: a few seconds of a song and four titles. The disc is the song's cover, the ring runs down
// the clip, and the marks count the rounds.
#import "Redesigned/Games/SGGamePane.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Games/SGGameMusic.h"
#import <stdlib.h>

#pragma mark - the disc

@interface SGSnippetDisc : SGGamePress
@property (nonatomic, strong) UIImage *cover;
@property (nonatomic) BOOL loading;
@property (nonatomic) SGGameCoverView *coverView;
@property (nonatomic) SGGameArtView *glyph;
@end

@implementation SGSnippetDisc

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _coverView = [[SGGameCoverView alloc] initWithFrame:CGRectZero];
    _coverView.userInteractionEnabled = NO;
    _coverView.radius = 1;
    [self addSubview:_coverView];
    _glyph = [[SGGameArtView alloc] initWithName:@"waveform"];
    _glyph.userInteractionEnabled = NO;
    [self addSubview:_glyph];
    return self;
}

- (void)setCover:(UIImage *)cover {
    _cover = cover;
    [_coverView setImage:cover animated:YES];
    _glyph.hidden = cover != nil;
}

- (void)setLoading:(BOOL)loading {
    _loading = loading;
    _glyph.name = loading ? @"ellipsis" : @"waveform";
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    CGRect square = CGRectMake((self.bounds.size.width - side) / 2, (self.bounds.size.height - side) / 2, side, side);
    _coverView.frame = square;
    _coverView.radius = side / 2;
    _glyph.frame = CGRectInset(square, side * 0.3, side * 0.3);
}

@end

#pragma mark - the ring

@interface SGSnippetRing : UIView
@property (nonatomic, strong) UIColor *fillColor;
- (void)setProgress:(CGFloat)progress animated:(BOOL)animated;
@end

@implementation SGSnippetRing {
    CAShapeLayer *_track;
    CAShapeLayer *_fill;
    CGFloat _progress;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _track = [CAShapeLayer layer];
    _track.fillColor = UIColor.clearColor.CGColor;
    _track.strokeColor = [UIColor colorWithWhite:1 alpha:0.16].CGColor;
    _track.lineWidth = 4;
    [self.layer addSublayer:_track];
    _fill = [CAShapeLayer layer];
    _fill.fillColor = UIColor.clearColor.CGColor;
    _fill.strokeColor = SGRAccent().CGColor;
    _fill.lineWidth = 4;
    _fill.lineCap = kCALineCapRound;
    [self.layer addSublayer:_fill];
    _fillColor = SGRAccent();
    return self;
}

- (void)setFillColor:(UIColor *)fillColor {
    _fillColor = fillColor;
    _fill.strokeColor = fillColor.CGColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    CGRect square = CGRectMake((self.bounds.size.width - side) / 2, (self.bounds.size.height - side) / 2, side, side);
    UIBezierPath *path = [UIBezierPath bezierPathWithOvalInRect:CGRectInset(square, 2, 2)];
    _track.path = path.CGPath;
    _track.frame = self.bounds;
    _fill.path = path.CGPath;
    _fill.frame = self.bounds;
    _fill.strokeEnd = _progress;
}

- (void)setProgress:(CGFloat)progress animated:(BOOL)animated {
    _progress = MAX(0, MIN(1, progress));
    if (animated) {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
        animation.fromValue = @(_fill.strokeEnd);
        animation.toValue = @(_progress);
        animation.duration = 0.2;
        [_fill addAnimation:animation forKey:@"progress"];
    }
    _fill.strokeEnd = _progress;
}

@end

#pragma mark - the marks

@interface SGSnippetMarks : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *marks;   // -1 to come, 0 missed, 1 right
@property (nonatomic) NSInteger stage;
@end

@implementation SGSnippetMarks

- (void)layoutSubviews {
    [super layoutSubviews];
    for (UIView *dot in self.subviews) [dot removeFromSuperview];
    CGFloat count = MAX(1, self.marks.count);
    CGFloat gap = 6, side = MIN(8, (self.bounds.size.width - gap * (count - 1)) / count);
    CGFloat total = count * side + (count - 1) * gap;
    for (NSInteger i = 0; i < (NSInteger)self.marks.count; i++) {
        UIView *dot = [UIView new];
        dot.layer.cornerRadius = side / 2;
        NSInteger mark = self.marks[i].integerValue;
        dot.backgroundColor = mark == 1 ? SGRAccent() : (mark == 0 ? [UIColor colorWithWhite:1 alpha:0.35] : [UIColor colorWithWhite:1 alpha:0.12]);
        dot.frame = CGRectMake((self.bounds.size.width - total) / 2 + i * (side + gap), (self.bounds.size.height - side) / 2, side, side);
        [self addSubview:dot];
    }
}

- (void)setMarks:(NSArray<NSNumber *> *)marks {
    _marks = [marks copy];
    [self setNeedsLayout];
}

- (void)setStage:(NSInteger)stage {
    _stage = stage;
    [self setNeedsLayout];
}

@end

#pragma mark - the game

@interface SGSnippetGame : SGGamePane
@end

@implementation SGSnippetGame {
    SGSnippetDisc *_disc;
    SGSnippetRing *_ring;
    SGSnippetMarks *_marks;
    UILabel *_title, *_artists, *_status;
    SGGameAnswerList *_answers;
    SGGameMusic *_music;
    SGGameSong *_current;
    NSArray<SGGameSong *> *_choices;
    NSMutableArray<NSNumber *> * _markValues;
    NSInteger _right, _streak, _bestStreak;
    BOOL _answered;
    NSTimer *_clipTimer;
}

+ (SGGameKind)game { return SGGameKindSnippet; }
- (NSString *)scoreArt { return @"waveform"; }

- (NSArray<SGGameStat *> *)resultStats {
    return @[[SGGameStat statWithArt:@"flame.fill" title:@"Best streak" value:[NSString stringWithFormat:@"%ld", (long)_bestStreak]]];
}

- (UIView *)makeBoard {
    UIView *board = [UIView new];
    _disc = [[SGSnippetDisc alloc] initWithFrame:CGRectZero];
    [_disc addTarget:self action:@selector(discTapped) forControlEvents:UIControlEventTouchUpInside];
    [board addSubview:_disc];
    _ring = [[SGSnippetRing alloc] initWithFrame:CGRectZero];
    _ring.userInteractionEnabled = NO;
    [board addSubview:_ring];
    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:18 weight:UIFontWeightSemibold];
    _title.textColor = SGRPrimary();
    _title.textAlignment = NSTextAlignmentCenter;
    [board addSubview:_title];
    _artists = [UILabel new];
    _artists.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
    _artists.textColor = SGRSecondary();
    _artists.textAlignment = NSTextAlignmentCenter;
    [board addSubview:_artists];
    _status = [self labelWithSize:13 color:SGRTertiary() lines:2];
    [board addSubview:_status];
    _marks = [[SGSnippetMarks alloc] initWithFrame:CGRectZero];
    [board addSubview:_marks];
    _answers = [[SGGameAnswerList alloc] initWithFrame:CGRectZero];
    _answers.rowHeight = 48;
    __weak typeof(self) weak = self;
    _answers.picked = ^(NSInteger index) { [weak picked:index]; };
    [board addSubview:_answers];
    _markValues = [NSMutableArray array];
    return board;
}

- (void)layoutBoard:(UIView *)board inStage:(CGRect)stage {
    board.frame = stage;
    CGFloat answersHeight = [_answers heightForCount:4];
    CGFloat top = 0;
    CGFloat disc = MIN(stage.size.width, stage.size.height - answersHeight - 160) * 0.62;
    _disc.frame = CGRectMake((stage.size.width - disc) / 2, top, disc, disc);
    _ring.frame = CGRectInset(_disc.frame, -8, -8);
    _marks.frame = CGRectMake(0, CGRectGetMaxY(_disc.frame) + 10, stage.size.width, 12);
    _title.frame = CGRectMake(0, CGRectGetMaxY(_marks.frame) + 10, stage.size.width, 24);
    _artists.frame = CGRectMake(0, CGRectGetMaxY(_title.frame), stage.size.width, 20);
    _status.frame = CGRectMake(0, CGRectGetMaxY(_artists.frame) + 4, stage.size.width, 32);
    _answers.frame = CGRectMake(0, stage.size.height - answersHeight, stage.size.width, answersHeight);
}

- (void)startPlay {
    if (self.round <= 1) {
        _streak = _bestStreak = 0;
        [_markValues removeAllObjects];
    }
    _answered = NO;
    [_ring setProgress:0 animated:NO];
    _current = [self nextSong];
    if (!_current) {
        [self finish];
        return;
    }
    _title.text = @"Which song is this?";
    _artists.text = @"";
    _status.text = @"Tap the disc to hear it again.";
    NSMutableArray *choices = [[self.deck decoysFor:_current count:MIN(3, self.deck.songs.count - 1)] mutableCopy];
    _right = choices.count;
    [choices insertObject:_current atIndex:_right];
    for (NSInteger i = choices.count - 1; i > 0; i--) {
        NSInteger j = arc4random_uniform((uint32_t)(i + 1));
        [choices exchangeObjectAtIndex:i withObjectAtIndex:j];
    }
    _right = [choices indexOfObject:_current];
    _choices = choices;
    [_answers resetStates];
    [_answers showSongs:choices animated:YES];
    _answers.enabled = YES;
    _marks.marks = _markValues;
    [_disc setCover:nil];
    [_disc setLoading:YES];
    SGGameLoadImage(_current.coverURL, ^(UIImage *image) { [self->_disc setCover:image]; });
    [self play];
}

- (SGGameSong *)nextSong {
    NSArray *songs = self.deck.songs;
    if (!songs.count) return nil;
    NSInteger index = (self.round - 1) * 3 % songs.count;
    return songs[index];
}

- (SGGameMusic *)music {
    if (!_music) _music = [[SGGameMusic alloc] initWithContext:self.deck.contextURI];
    return _music;
}

- (void)play {
    [_clipTimer invalidate];
    _clipTimer = nil;
    SGGameClip *clip = [SGGameClip new];
    clip.uri = _current.uri;
    clip.previewURL = _current.previewURL;
    clip.start = 0;
    clip.duration = 4;
    if (![self music]) return;
    BOOL playing = [_music playClip:clip from:15000 until:19000 voice:YES];
    if (!playing) {
        _status.text = @"No preview for this song.";
        return;
    }
    _status.text = @"Listen…";
    __block CGFloat progress = 0;
    _clipTimer = [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer) {
        progress += 0.01 / 4.0;
        [self->_ring setProgress:progress animated:YES];
        if (progress >= 1) [timer invalidate];
    }];
}

- (void)discTapped {
    if (!_answered) [self play];
}

- (void)picked:(NSInteger)index {
    if (_answered) return;
    _answered = YES;
    [_clipTimer invalidate];
    [_music stopClip];
    [_ring setProgress:1 animated:YES];
    _answers.enabled = NO;
    if (index == _right) {
        [_answers setState:SGGameAnswerStateRight at:index];
        _streak++;
        _bestStreak = MAX(_bestStreak, _streak);
        [_markValues addObject:@1];
        [self award:100];
        _status.text = _current.title;
        [self after:1.0 run:^{ [self nextRound]; }];
    } else {
        _streak = 0;
        [_markValues addObject:@0];
        [_answers setState:SGGameAnswerStateWrong at:index];
        [_answers setState:SGGameAnswerStateRight at:_right];
        _status.text = [NSString stringWithFormat:@"It was %@", _current.title];
        [self after:1.3 run:^{ [self nextRound]; }];
    }
    _marks.marks = _markValues;
}

- (void)stopPlay {
    [_clipTimer invalidate];
    [_music stopClip];
}

@end
