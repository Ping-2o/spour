// Years: five songs as cards, to be dragged into the order they came out. Checking marks each card
// and scores 20 a card that sits where it belongs.
#import "Redesigned/Games/SGGamePane.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import <stdlib.h>

@interface SGYearsCard : SGGamePlate
@property (nonatomic, strong) SGGameSong *song;
@property (nonatomic, readonly) SGGameCoverView *cover;
@property (nonatomic, readonly) UILabel *title;
@property (nonatomic, readonly) UILabel *artists;
@property (nonatomic, readonly) UILabel *year;
@property (nonatomic) BOOL checked;
@property (nonatomic) BOOL right;
@property (nonatomic) NSInteger slot;
@end

@implementation SGYearsCard {
    SGGameCoverView *_cover;
    UILabel *_title, *_artists, *_year;
    SGGameArtView *_grip, *_check;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.radius = 14;
    _cover = [[SGGameCoverView alloc] initWithFrame:CGRectZero];
    _cover.radius = 8;
    [self addSubview:_cover];
    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _title.textColor = SGRPrimary();
    [self addSubview:_title];
    _artists = [UILabel new];
    _artists.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
    _artists.textColor = SGRSecondary();
    [self addSubview:_artists];
    _year = [UILabel new];
    _year.font = [UIFont monospacedDigitSystemFontOfSize:16 weight:UIFontWeightBold];
    _year.textColor = SGRSecondary();
    _year.textAlignment = NSTextAlignmentRight;
    [self addSubview:_year];
    _grip = [[SGGameArtView alloc] initWithName:@"line.3.horizontal"];
    [self addSubview:_grip];
    _check = [[SGGameArtView alloc] initWithName:@"checkmark.circle.fill"];
    _check.hidden = YES;
    [self addSubview:_check];
    return self;
}

- (SGGameCoverView *)cover { return _cover; }
- (UILabel *)title { return _title; }
- (UILabel *)artists { return _artists; }
- (UILabel *)year { return _year; }

- (void)setSong:(SGGameSong *)song {
    _song = song;
    _title.text = song.title;
    _artists.text = song.artistLine;
    _year.text = song.year > 1000 ? [NSString stringWithFormat:@"%ld", (long)song.year] : @"?";
    SGGameLoadImage(song.coverURL, ^(UIImage *image) { [self->_cover setImage:image animated:NO]; });
}

- (void)setChecked:(BOOL)checked {
    _checked = checked;
    _check.hidden = !checked;
    _check.name = _right ? @"checkmark.circle.fill" : @"xmark.circle.fill";
    _check.tintColor = _right ? SGRAccent() : UIColor.systemRedColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = self.bounds.size.height;
    _cover.frame = CGRectMake(12, (h - 44) / 2, 44, 44);
    _grip.frame = CGRectMake(self.bounds.size.width - 40, (h - 24) / 2, 24, 24);
    _check.frame = CGRectMake(self.bounds.size.width - 72, (h - 24) / 2, 24, 24);
    CGFloat lead = 68, trail = self.bounds.size.width - 84;
    _title.frame = CGRectMake(lead, 14, trail - lead, 22);
    _artists.frame = CGRectMake(lead, 36, trail - lead, 18);
    _year.frame = CGRectMake(trail, 14, 72, 22);
    _year.hidden = NO;
}

@end

@interface SGYearsGame : SGGamePane
@end

@implementation SGYearsGame {
    UIView *_column;
    NSMutableArray<SGYearsCard *> *_cards;
    NSMutableArray<SGGameSong *> *_order;
    UIButton *_check;
    UILabel *_status;
    BOOL _done;
}

+ (SGGameKind)game { return SGGameKindYears; }
- (NSInteger)maximumScore { return 100; }

- (NSArray<SGGameStat *> *)resultStats {
    NSInteger right = 0;
    for (SGYearsCard *card in _cards) if (card.right) right++;
    return @[[SGGameStat statWithArt:@"checkmark.circle.fill" title:@"In place" value:[NSString stringWithFormat:@"%ld/%lu", (long)right, (unsigned long)_cards.count]]];
}

- (UIView *)makeBoard {
    UIView *board = [UIView new];
    _column = [UIView new];
    [board addSubview:_column];
    _status = [self labelWithSize:13 color:SGRSecondary() lines:2];
    _status.text = @"Oldest at the top.";
    [board addSubview:_status];
    _check = [UIButton buttonWithType:UIButtonTypeSystem];
    [_check setTitle:@"Check" forState:UIControlStateNormal];
    [_check setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    _check.backgroundColor = SGRAccent();
    _check.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _check.layer.cornerRadius = 22;
    [_check addTarget:self action:@selector(checkTapped) forControlEvents:UIControlEventTouchUpInside];
    [board addSubview:_check];
    _cards = [NSMutableArray array];
    return board;
}

- (void)layoutBoard:(UIView *)board inStage:(CGRect)stage {
    board.frame = stage;
    CGFloat cardHeight = 68, gap = 8;
    CGFloat height = _cards.count * cardHeight + MAX(0, (NSInteger)_cards.count - 1) * gap;
    _column.frame = CGRectMake(0, 0, stage.size.width, height);
    for (NSInteger i = 0; i < (NSInteger)_cards.count; i++) {
        if (_cards[i].checked) continue;
        _cards[i].frame = CGRectMake(0, i * (cardHeight + gap), stage.size.width, cardHeight);
    }
    _status.frame = CGRectMake(0, CGRectGetMaxY(_column.frame) + 12, stage.size.width, 32);
    _check.frame = CGRectMake((stage.size.width - 180) / 2, stage.size.height - 48, 180, 44);
}

- (void)startPlay {
    _done = NO;
    for (SGYearsCard *card in _cards) [card removeFromSuperview];
    [_cards removeAllObjects];
    _order = [NSMutableArray array];
    NSArray *songs = self.deck.yearSongs;
    if (songs.count < 2) songs = self.deck.songs;
    NSMutableArray *pool = [songs mutableCopy];
    for (NSInteger i = pool.count - 1; i > 0; i--) {
        NSInteger j = arc4random_uniform((uint32_t)(i + 1));
        [pool exchangeObjectAtIndex:i withObjectAtIndex:j];
    }
    for (NSInteger i = 0; i < MIN(5, (NSInteger)pool.count); i++) [_order addObject:pool[i]];
    NSInteger index = 0;
    for (SGGameSong *song in _order) {
        SGYearsCard *card = [[SGYearsCard alloc] initWithFrame:CGRectZero];
        card.song = song;
        card.slot = index++;
        UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
        [card addGestureRecognizer:pan];
        [_column addSubview:card];
        [_cards addObject:card];
    }
    _check.hidden = _cards.count < 2;
    [self.view setNeedsLayout];
}

- (void)dragged:(UIPanGestureRecognizer *)pan {
    if (_done) return;
    SGYearsCard *card = (SGYearsCard *)pan.view;
    CGPoint translation = [pan translationInView:_column];
    if (pan.state == UIGestureRecognizerStateBegan) {
        [_column bringSubviewToFront:card];
        [UIView animateWithDuration:0.15 animations:^{
            card.transform = CGAffineTransformMakeScale(1.03, 1.03);
            card.layer.zPosition = 10;
        }];
    }
    card.center = CGPointMake(card.center.x, card.center.y + translation.y);
    [pan setTranslation:CGPointZero inView:_column];
    if (pan.state == UIGestureRecognizerStateEnded || pan.state == UIGestureRecognizerStateCancelled) {
        NSInteger target = 0;
        for (NSInteger i = 0; i < (NSInteger)_cards.count; i++) {
            if (i == card.slot) continue;
            if (card.center.y > CGRectGetMidY(_cards[i].frame)) target = MAX(target, i + (card.slot > i ? 0 : 1));
        }
        target = MAX(0, MIN((NSInteger)_cards.count - 1, target));
        [self moveCard:card to:target];
        [UIView animateWithDuration:0.2 animations:^{
            card.transform = CGAffineTransformIdentity;
            [self layoutBoard:self.board inStage:[self stageRect]];
        }];
    }
}

- (void)moveCard:(SGYearsCard *)card to:(NSInteger)target {
    NSMutableArray *order = [_cards mutableCopy];
    [order removeObject:card];
    [order insertObject:card atIndex:target];
    for (NSInteger i = 0; i < (NSInteger)order.count; i++) ((SGYearsCard *)order[i]).slot = i;
    [_cards setArray:order];
    SGGameHaptic(0);
}

- (void)checkTapped {
    if (_done) return;
    _done = YES;
    NSArray *sorted = [_cards sortedArrayUsingComparator:^NSComparisonResult(SGYearsCard *a, SGYearsCard *b) {
        return a.song.year < b.song.year ? NSOrderedAscending : (a.song.year > b.song.year ? NSOrderedDescending : NSOrderedSame);
    }];
    NSInteger right = 0;
    for (SGYearsCard *card in _cards) {
        SGYearsCard *placed = (SGYearsCard *)sorted[card.slot];
        card.right = card.song.year == placed.song.year;
        card.checked = YES;
        if (card.right) right++;
    }
    [self setScore:right * 20 animated:YES];
    _status.text = [NSString stringWithFormat:@"%ld of %lu in place.", (long)right, (unsigned long)_cards.count];
    _check.hidden = YES;
    [self after:1.2 run:^{ [self finish]; }];
}

- (void)stopPlay {
    _done = YES;
}

@end
