// Cover: the playlist's cover comes in a piece at a time and the player names the song from four
// titles. A right answer is worth more the fewer pieces were showing; a wrong one turns a choice
// down and uncovers another piece.
#import "Redesigned/Games/SGGamePane.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import <stdlib.h>

#pragma mark - the mosaic

@interface SGGameCoverMosaicView : UIView
- (void)showShadow:(BOOL)shadow;
- (void)showImage:(UIImage *)image level:(NSInteger)level duration:(NSTimeInterval)duration;
- (void)showSharp:(UIImage *)image duration:(NSTimeInterval)duration;
- (void)clearWithDuration:(NSTimeInterval)duration;
- (void)setWaiting:(BOOL)waiting;
@end

@implementation SGGameCoverMosaicView {
    UIView *_clip;
    NSMutableArray<UIImageView *> *_pictures;
    SGGameArtView *_disc;
    BOOL _waiting;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _clip = [UIView new];
    _clip.clipsToBounds = YES;
    _clip.layer.cornerRadius = 18;
    _clip.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_clip];
    _pictures = [NSMutableArray array];
    for (NSInteger i = 0; i < 9; i++) {
        UIImageView *picture = [UIImageView new];
        picture.contentMode = UIViewContentModeScaleAspectFill;
        picture.clipsToBounds = YES;
        picture.alpha = 0;
        [_clip addSubview:picture];
        [_pictures addObject:picture];
    }
    _disc = [[SGGameArtView alloc] initWithName:@"music.note"];
    [self addSubview:_disc];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _clip.frame = self.bounds;
    _disc.frame = CGRectMake(self.bounds.size.width / 2 - 28, self.bounds.size.height / 2 - 28, 56, 56);
    NSInteger side = 3;
    CGFloat w = self.bounds.size.width / side, h = self.bounds.size.height / side;
    for (NSInteger i = 0; i < (NSInteger)_pictures.count; i++) {
        NSInteger row = i / side, column = i % side;
        _pictures[i].frame = CGRectMake(column * w, row * h, w, h);
        _pictures[i].layer.contentsRect = CGRectMake(column / (CGFloat)side, row / (CGFloat)side,
                                                    1.0 / side, 1.0 / side);
        _pictures[i].layer.contentsGravity = kCAGravityResizeAspectFill;
    }
}

- (void)showShadow:(BOOL)shadow {
    self.layer.shadowOpacity = shadow ? 0.4 : 0;
    self.layer.shadowRadius = 18;
    self.layer.shadowOffset = CGSizeMake(0, 10);
    self.layer.shadowColor = UIColor.blackColor.CGColor;
}

- (void)showImage:(UIImage *)image level:(NSInteger)level duration:(NSTimeInterval)duration {
    for (NSInteger i = 0; i < (NSInteger)_pictures.count; i++) {
        UIImageView *picture = _pictures[i];
        if (picture.image != image) picture.image = image;
        BOOL shown = i < level;
        if (shown && picture.alpha < 1) {
            [UIView animateWithDuration:duration delay:i * 0.03 options:UIViewAnimationOptionAllowUserInteraction
                             animations:^{ picture.alpha = 1; } completion:nil];
        }
    }
    _disc.hidden = level > 0;
}

- (void)showSharp:(UIImage *)image duration:(NSTimeInterval)duration {
    [self showImage:image level:_pictures.count duration:duration];
}

- (void)clearWithDuration:(NSTimeInterval)duration {
    for (UIImageView *picture in _pictures) {
        [UIView animateWithDuration:duration animations:^{ picture.alpha = 0; }];
    }
    _disc.hidden = NO;
}

- (void)setWaiting:(BOOL)waiting {
    _waiting = waiting;
    _disc.alpha = waiting ? 1 : 0;
}

@end

#pragma mark - the game

// One round of Cover: the song, the four choices, which of them is right, the sharp cover and the
// pieces revealed so far.
@interface SGGameCoverRound : NSObject
@property (nonatomic, strong) SGGameSong *song;
@property (nonatomic, copy) NSArray<SGGameSong *> *choices;
@property (nonatomic) NSInteger right;
@property (nonatomic, strong) UIImage *sharp;
@property (nonatomic, copy) NSArray<NSNumber *> *levels;
@end

@implementation SGGameCoverRound
@end

@interface SGCoverGame : SGGamePane
@end

@implementation SGCoverGame {
    SGGameCoverMosaicView *_cover;
    SGGameProgressLine *_line;
    UILabel *_status;
    SGGameAnswerList *_answers;
    SGGameSong *_current;
    SGGameCoverRound *_roundInfo;
    NSArray<SGGameSong *> *_choices;
    NSInteger _right, _wrongs, _named, _streak, _bestStreak, _misses;
    BOOL _answered;
    NSTimer *_stepTimer;
    NSInteger _step;
}

+ (SGGameKind)game { return SGGameKindCover; }

- (NSString *)scoreArt { return @"photo.on.rectangle.angled"; }

- (NSArray<SGGameStat *> *)resultStats {
    return @[[SGGameStat statWithArt:@"checkmark.circle.fill" title:@"Named" value:[NSString stringWithFormat:@"%ld", (long)_named]],
             [SGGameStat statWithArt:@"flame.fill" title:@"Best streak" value:[NSString stringWithFormat:@"%ld", (long)_bestStreak]]];
}

- (UIView *)makeBoard {
    UIView *board = [UIView new];
    _cover = [[SGGameCoverMosaicView alloc] initWithFrame:CGRectZero];
    [_cover showShadow:YES];
    [board addSubview:_cover];
    _line = [[SGGameProgressLine alloc] initWithFrame:CGRectZero];
    [board addSubview:_line];
    _status = [self labelWithSize:13 color:SGRSecondary() lines:2];
    [board addSubview:_status];
    _answers = [[SGGameAnswerList alloc] initWithFrame:CGRectZero];
    _answers.rowHeight = 48;
    __weak typeof(self) weak = self;
    _answers.picked = ^(NSInteger index) { [weak picked:index]; };
    [board addSubview:_answers];
    return board;
}

- (void)layoutBoard:(UIView *)board inStage:(CGRect)stage {
    board.frame = stage;
    CGFloat answersHeight = [_answers heightForCount:4];
    CGFloat side = MIN(stage.size.width, stage.size.height - answersHeight - 96);
    _cover.frame = CGRectMake((stage.size.width - side) / 2, 0, side, side);
    _line.frame = CGRectMake(0, CGRectGetMaxY(_cover.frame) + 12, stage.size.width, 6);
    _status.frame = CGRectMake(0, CGRectGetMaxY(_line.frame) + 8, stage.size.width, 32);
    _answers.frame = CGRectMake(0, stage.size.height - answersHeight, stage.size.width, answersHeight);
}

- (void)startPlay {
    if (self.round <= 1) _named = _streak = _bestStreak = _misses = 0;
    [_stepTimer invalidate];
    _stepTimer = nil;
    _current = [self nextSong];
    if (!_current) {
        _status.text = @"No covers in this playlist.";
        [self finish];
        return;
    }
    [self buildRound];
}

- (SGGameSong *)nextSong {
    NSArray *songs = self.deck.coverSongs.count ? self.deck.coverSongs : self.deck.songs;
    if (!songs.count) return nil;
    NSInteger index = self.round - 1;
    if ([self rounds] > 1) index = (index * 7 + 3) % songs.count;   // a spread, not the same order twice
    return songs[index % songs.count];
}

- (void)buildRound {
    _answered = NO;
    _wrongs = 0;
    _step = 1;
    NSInteger decoyCount = MIN(3, self.deck.songs.count - 1);
    NSArray<SGGameSong *> *decoys = [self.deck decoysFor:_current count:decoyCount];
    NSMutableArray<SGGameSong *> *choices = [decoys mutableCopy];
    _right = choices.count;
    [choices insertObject:_current atIndex:_right];
    // Shuffle, keeping the right answer's new place.
    for (NSInteger i = choices.count - 1; i > 0; i--) {
        NSInteger j = arc4random_uniform((uint32_t)(i + 1));
        [choices exchangeObjectAtIndex:i withObjectAtIndex:j];
    }
    _right = [choices indexOfObject:_current];
    _choices = choices;
    _roundInfo = [SGGameCoverRound new];
    _roundInfo.song = _current;
    _roundInfo.choices = choices;
    _roundInfo.right = _right;
    _roundInfo.levels = @[@1, @3, @5, @7, @9];
    [_answers resetStates];
    [_answers showSongs:choices animated:YES];
    _answers.enabled = YES;
    _status.text = @"Which song is this cover from?";
    [_line setProgress:0 animated:NO];
    [_cover clearWithDuration:0.15];
    __weak typeof(self) weak = self;
    SGGameLoadImage(_current.coverURL, ^(UIImage *image) {
        SGCoverGame *strong = weak;
        if (!strong || !image) return;
        [strong->_cover showImage:image level:1 duration:0.2];
    });
    _stepTimer = [NSTimer scheduledTimerWithTimeInterval:1.2 target:self selector:@selector(stepDue:) userInfo:nil repeats:YES];
}

- (void)stepDue:(NSTimer *)timer {
    if (_answered) return;
    _step++;
    [_line setProgress:MIN(1, _step / 8.0) animated:YES];
    SGGameLoadImage(_current.coverURL, ^(UIImage *image) {
        if (image) [self->_cover showImage:image level:MIN(9, self->_step) duration:0.25];
    });
    if (_step >= 8) {
        [timer invalidate];
        _stepTimer = nil;
        _misses++;
        [self revealAnswer];
    }
}

- (void)picked:(NSInteger)index {
    if (_answered) return;
    if (index == _right) {
        _answered = YES;
        [_stepTimer invalidate];
        _stepTimer = nil;
        _named++;
        _streak++;
        _bestStreak = MAX(_bestStreak, _streak);
        [_answers setState:SGGameAnswerStateRight at:index];
        _answers.enabled = NO;
        NSInteger points = MAX(10, 100 - _wrongs * 25);
        [self award:points];
        _status.text = [NSString stringWithFormat:@"%@ · +%ld", _current.title, (long)points];
        SGGameLoadImage(_current.coverURL, ^(UIImage *image) { [self->_cover showSharp:image duration:0.2]; });
        [self after:1.1 run:^{ [self nextRound]; }];    } else {
        _wrongs++;
        _streak = 0;
        [_answers setState:SGGameAnswerStateWrong at:index];
        SGGameHaptic(1);
        if (_wrongs >= 3) {
            _answered = YES;
            [_stepTimer invalidate];
            _stepTimer = nil;
            [self revealAnswer];
        }
    }
}

- (void)revealAnswer {
    _answered = YES;
    _answers.enabled = NO;
    [_answers setState:SGGameAnswerStateRight at:_right];
    SGGameLoadImage(_current.coverURL, ^(UIImage *image) { [self->_cover showSharp:image duration:0.2]; });
    _status.text = [NSString stringWithFormat:@"It was %@", _current.title];
    [self after:1.4 run:^{ [self nextRound]; }];
}

- (void)stopPlay {
    [_stepTimer invalidate];
    _stepTimer = nil;
}

@end
