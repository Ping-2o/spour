// Pairs: a grid of covers face down, two turned at a time. A pair stays up; a miss turns back after
// a beat. The score is the number of pairs turned, so less is better.
#import "Redesigned/Games/SGGamePane.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import <stdlib.h>

@interface SGPairsCard : SGGamePress
@property (nonatomic, copy) NSString *pairKey;
@property (nonatomic, strong) UIImage *face;
@property (nonatomic) BOOL showsFace;
- (void)showFace:(BOOL)showsFace animated:(BOOL)animated;
@end

@implementation SGPairsCard {
    SGGameCoverView *_art;
    SGGameArtView *_back;
    UIView *_shade;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.layer.cornerRadius = 12;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    _art = [[SGGameCoverView alloc] initWithFrame:CGRectZero];
    _art.radius = 12;
    _art.userInteractionEnabled = NO;
    _art.hidden = YES;
    [self addSubview:_art];
    _back = [[SGGameArtView alloc] initWithName:@"music.note"];
    _back.userInteractionEnabled = NO;
    [self addSubview:_back];
    _shade = [UIView new];
    _shade.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    _shade.userInteractionEnabled = NO;
    _shade.hidden = YES;
    [self addSubview:_shade];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _art.frame = self.bounds;
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height) * 0.4;
    _back.frame = CGRectMake((self.bounds.size.width - side) / 2, (self.bounds.size.height - side) / 2, side, side);
    _shade.frame = self.bounds;
}

- (void)setFace:(UIImage *)face {
    _face = face;
    _art.image = face;
}

- (void)showFace:(BOOL)showsFace animated:(BOOL)animated {
    _showsFace = showsFace;
    void (^change)(void) = ^{
        self->_art.hidden = !showsFace;
        self->_back.hidden = showsFace;
        self->_shade.hidden = !showsFace;
        self.backgroundColor = showsFace ? UIColor.clearColor : [UIColor colorWithWhite:1 alpha:0.08];
    };
    if (animated) [UIView transitionWithView:self duration:0.2 options:UIViewAnimationOptionTransitionFlipFromLeft animations:change completion:nil];
    else change();
}

@end

@interface SGPairsGame : SGGamePane
@end

@implementation SGPairsGame {
    UIView *_table;
    NSMutableArray<SGPairsCard *> *_cards;
    UILabel *_status;
    SGPairsCard *_first, *_second;
    NSInteger _moves, _found, _missed, _pairs;
    BOOL _over, _dealing;
}

+ (SGGameKind)game { return SGGameKindPairs; }
- (BOOL)lowerIsBetter { return YES; }
- (NSString *)scoreVariant { return @"moves"; }
- (NSString *)scoreArt { return @"rectangle.on.rectangle"; }

- (NSArray<SGGameStat *> *)resultStats {
    return @[[SGGameStat statWithArt:@"square.grid.2x2.fill" title:@"Pairs" value:[NSString stringWithFormat:@"%ld", (long)_found]],
             [SGGameStat statWithArt:@"xmark.circle.fill" title:@"Misses" value:[NSString stringWithFormat:@"%ld", (long)_missed]]];
}

- (UIView *)makeBoard {
    UIView *board = [UIView new];
    _table = [UIView new];
    [board addSubview:_table];
    _status = [self labelWithSize:13 color:SGRSecondary() lines:2];
    _status.text = @"Turn two cards and find the matching covers.";
    [board addSubview:_status];
    _cards = [NSMutableArray array];
    return board;
}

- (void)layoutBoard:(UIView *)board inStage:(CGRect)stage {
    board.frame = stage;
    CGFloat grid = MIN(stage.size.width, stage.size.height - 44);
    _table.frame = CGRectMake((stage.size.width - grid) / 2, 0, grid, grid);
    _status.frame = CGRectMake(0, CGRectGetMaxY(_table.frame) + 10, stage.size.width, 34);
    NSInteger columns = 4;
    CGFloat gap = 8, side = (grid - gap * (columns - 1)) / columns;
    for (NSInteger i = 0; i < (NSInteger)_cards.count; i++) {
        _cards[i].frame = CGRectMake((i % columns) * (side + gap), (i / columns) * (side + gap), side, side);
    }
}

- (void)startPlay {
    if (self.round <= 1) {
        _moves = _found = _missed = 0;
        _first = _second = nil;
        _over = NO;
        [self setScore:0 animated:NO];
        [self deal];
    }
}

- (void)deal {
    for (SGPairsCard *card in _cards) [card removeFromSuperview];
    [_cards removeAllObjects];
    NSMutableArray<SGGameSong *> *pool = [NSMutableArray array];
    NSArray *songs = self.deck.coverSongs.count ? self.deck.coverSongs : self.deck.songs;
    for (NSInteger i = 0; i < 8 && songs.count; i++) [pool addObject:songs[i % songs.count]];
    _pairs = pool.count;
    NSMutableArray<SGGameSong *> *deck = [NSMutableArray array];
    for (SGGameSong *song in pool) {
        [deck addObject:song];
        [deck addObject:song];
    }
    for (NSInteger i = deck.count - 1; i > 0; i--) {
        NSInteger j = arc4random_uniform((uint32_t)(i + 1));
        [deck exchangeObjectAtIndex:i withObjectAtIndex:j];
    }
    for (SGGameSong *song in deck) {
        SGPairsCard *card = [[SGPairsCard alloc] initWithFrame:CGRectZero];
        card.pairKey = song.uri ?: song.title;
        [card addTarget:self action:@selector(cardTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_table addSubview:card];
        [_cards addObject:card];
        SGGameLoadImage(song.coverURL, ^(UIImage *image) { [card setFace:image]; });
    }
    [self.view setNeedsLayout];
}

- (void)cardTapped:(SGPairsCard *)card {
    if (_over || _dealing || card.showsFace || card == _first) return;
    [card showFace:YES animated:YES];
    if (!_first) {
        _first = card;
        return;
    }
    _second = card;
    _moves++;
    [self setScore:_moves animated:YES];
    if ([_first.pairKey isEqualToString:_second.pairKey]) {
        _found++;
        _first = _second = nil;
        if (_found >= _pairs) {
            _over = YES;
            _status.text = @"All pairs found.";
            [self after:0.5 run:^{ [self finish]; }];
        }
    } else {
        _dealing = YES;
        _missed++;
        SGPairsCard *a = _first, *b = _second;
        _first = _second = nil;
        [self after:0.7 run:^{
            [a showFace:NO animated:YES];
            [b showFace:NO animated:YES];
            self->_dealing = NO;
        }];
    }
}

- (void)stopPlay {
    _over = YES;
}

@end
