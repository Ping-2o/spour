// Puzzle: the cover cut into a grid with one square missing, slid back into place. The number of
// moves is the score: 100 points, less two for every move.
#import "Redesigned/Games/SGGamePane.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import <stdlib.h>

@interface SGPuzzleTile : UIView
@property (nonatomic, readonly) UIImageView *face;
@property (nonatomic, readonly) UIView *veil;
@property (nonatomic) CGFloat radius;
@end

@implementation SGPuzzleTile {
    UIImageView *_face;
    UIView *_veil;
    CGFloat _radius;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.clipsToBounds = YES;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _radius = 6;
    _face = [UIImageView new];
    _face.contentMode = UIViewContentModeScaleAspectFill;
    _face.clipsToBounds = YES;
    _face.layer.contentsGravity = kCAGravityResizeAspectFill;
    [self addSubview:_face];
    _veil = [UIView new];
    _veil.backgroundColor = [UIColor colorWithWhite:0 alpha:0.25];
    [self addSubview:_veil];
    return self;
}

- (UIImageView *)face { return _face; }
- (UIView *)veil { return _veil; }

- (void)setRadius:(CGFloat)radius {
    _radius = radius;
    self.layer.cornerRadius = radius;
    _face.layer.cornerRadius = radius;
    [self setNeedsLayout];
}

- (CGFloat)radius { return _radius; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _face.frame = self.bounds;
    _veil.frame = self.bounds;
    self.layer.cornerRadius = _radius;
    _face.layer.cornerRadius = _radius;
}

@end

// The side count, 3 to 5, as a segmented row. A choice is stored under Chroma's key.
@interface SGPuzzleSizeChoice : UIControl
- (instancetype)initWithSide:(NSInteger)side;
@property (nonatomic, readonly) NSInteger side;
@end

@implementation SGPuzzleSizeChoice {
    UISegmentedControl *_segments;
}

- (instancetype)initWithSide:(NSInteger)side {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _segments = [[UISegmentedControl alloc] initWithItems:@[@"3 × 3", @"4 × 4", @"5 × 5"]];
    _segments.selectedSegmentIndex = MAX(0, MIN(2, side - 3));
    _segments.selectedSegmentTintColor = [SGRAccent() colorWithAlphaComponent:0.35];
    [_segments setTitleTextAttributes:@{NSForegroundColorAttributeName: SGRPrimary()} forState:UIControlStateNormal];
    [_segments addTarget:self action:@selector(changed) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_segments];
    return self;
}

- (void)changed {
    SGGameSetPuzzleSide(self.side);
    [self sendActionsForControlEvents:UIControlEventValueChanged];
}

- (NSInteger)side { return _segments.selectedSegmentIndex + 3; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _segments.frame = self.bounds;
}

@end

@interface SGPuzzleGame : SGGamePane
@end

@implementation SGPuzzleGame {
    UIView *_grid;
    NSMutableArray<SGPuzzleTile *> *_tiles;
    NSMutableArray<NSNumber *> *_order;
    UIImage *_image;
    NSInteger _n, _moves, _side, _emptySlot;
    CGFloat _tileSide, _gap;
    BOOL _begun, _solved;
}

+ (SGGameKind)game { return SGGameKindPuzzle; }
- (NSString *)scoreVariant { return @"points"; }
- (NSInteger)maximumScore { return 100; }

- (NSArray<SGGameStat *> *)resultStats {
    return @[[SGGameStat statWithArt:@"arrow.left.arrow.right" title:@"Moves" value:[NSString stringWithFormat:@"%ld", (long)_moves]]];
}

- (UIControl *)startAccessory {
    return [[SGPuzzleSizeChoice alloc] initWithSide:SGGamePuzzleSide()];
}

- (void)startChoiceChanged {
    _side = SGGamePuzzleSide();
}

- (UIView *)makeBoard {
    UIView *board = [UIView new];
    _grid = [UIView new];
    [board addSubview:_grid];
    _tiles = [NSMutableArray array];
    _order = [NSMutableArray array];
    return board;
}

- (void)layoutBoard:(UIView *)board inStage:(CGRect)stage {
    board.frame = stage;
    CGFloat side = MIN(stage.size.width, stage.size.height);
    _grid.frame = CGRectMake((stage.size.width - side) / 2, (stage.size.height - side) / 2, side, side);
    _gap = 4;
    _tileSide = (side - _gap * (_n + 1)) / _n;
    for (NSInteger slot = 0; slot < (NSInteger)_order.count; slot++) {
        NSInteger tile = _order[slot].integerValue;
        if (tile < 0) continue;
        SGPuzzleTile *view = _tiles[tile];
        view.frame = [self frameForSlot:slot];
        NSInteger row = tile / _n, column = tile % _n;
        view.face.layer.contentsRect = CGRectMake(column / (CGFloat)_n, row / (CGFloat)_n, 1.0 / _n, 1.0 / _n);
    }
}

- (CGRect)frameForSlot:(NSInteger)slot {
    NSInteger row = slot / _n, column = slot % _n;
    return CGRectMake(_gap + column * (_tileSide + _gap), _gap + row * (_tileSide + _gap), _tileSide, _tileSide);
}

- (void)startPlay {
    _solved = NO;
    _moves = 0;
    [self setScore:100 animated:NO];
    _n = _side ?: SGGamePuzzleSide();
    _side = _n;
    [self buildGrid];
    [self loadCover];
    [self scatter];
}

- (void)buildGrid {
    for (SGPuzzleTile *tile in _tiles) [tile removeFromSuperview];
    [_tiles removeAllObjects];
    [_order removeAllObjects];
    for (NSInteger i = 0; i < _n * _n - 1; i++) {
        SGPuzzleTile *tile = [[SGPuzzleTile alloc] initWithFrame:CGRectZero];
        tile.radius = 8;
        tile.tag = i;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tileTapped:)];
        [tile addGestureRecognizer:tap];
        [_grid addSubview:tile];
        [_tiles addObject:tile];
        [_order addObject:@(i)];
    }
    [_order addObject:@(-1)];
    _emptySlot = _n * _n - 1;
    [self.view setNeedsLayout];
}

- (void)loadCover {
    NSArray *songs = self.deck.coverSongs.count ? self.deck.coverSongs : self.deck.songs;
    SGGameSong *song = songs.count ? songs[0] : nil;
    if (!song.coverURL) return;
    SGGameLoadImage(song.coverURL, ^(UIImage *image) {
        self->_image = image;
        for (SGPuzzleTile *tile in self->_tiles) tile.face.image = image;
    });
}

- (void)scatter {
    // Legal moves only, so the puzzle can always be put back.
    for (NSInteger i = 0; i < 200; i++) [self slideNeighbour:[self randomNeighbourOfEmpty]];
    _moves = 0;
    [self setScore:100 animated:NO];
    _begun = YES;
}

- (NSInteger)randomNeighbourOfEmpty {
    NSInteger row = _emptySlot / _n, column = _emptySlot % _n;
    NSMutableArray<NSNumber *> *slots = [NSMutableArray array];
    if (row > 0) [slots addObject:@(_emptySlot - _n)];
    if (row < _n - 1) [slots addObject:@(_emptySlot + _n)];
    if (column > 0) [slots addObject:@(_emptySlot - 1)];
    if (column < _n - 1) [slots addObject:@(_emptySlot + 1)];
    return slots[arc4random_uniform((uint32_t)slots.count)].integerValue;
}

- (void)slideNeighbour:(NSInteger)slot {
    if (slot < 0 || slot >= (NSInteger)_order.count) return;
    [_order exchangeObjectAtIndex:slot withObjectAtIndex:_emptySlot];
    _emptySlot = slot;
}

- (void)tileTapped:(UITapGestureRecognizer *)tap {
    if (!_begun || _solved) return;
    NSInteger slot = [_order indexOfObject:@(tap.view.tag)];
    NSInteger row = slot / _n, column = slot % _n;
    NSInteger emptyRow = _emptySlot / _n, emptyColumn = _emptySlot % _n;
    BOOL beside = (row == emptyRow && labs(column - emptyColumn) == 1) || (column == emptyColumn && labs(row - emptyRow) == 1);
    if (!beside) return;
    [self slideNeighbour:slot];
    _moves++;
    [self setScore:MAX(0, 100 - _moves * 2) animated:YES];
    [UIView animateWithDuration:0.15 animations:^{ [self layoutBoard:self.board inStage:[self stageRect]]; }];
    SGGameHaptic(0);
    [self checkSolved];
}

- (void)checkSolved {
    for (NSInteger i = 0; i < (NSInteger)_order.count - 1; i++) {
        if (_order[i].integerValue != i) return;
    }
    _solved = YES;
    [self after:0.4 run:^{
        [self finishRecording:YES];
    }];
}

- (void)stopPlay {
    _begun = NO;
}

@end
