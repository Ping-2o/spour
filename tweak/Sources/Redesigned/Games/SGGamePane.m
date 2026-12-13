// The shell of a game. See SGGamePane.h.
#import "Redesigned/Games/SGGamePane.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Games/SGGameMusic.h"

static const CGFloat kHeader = 44, kHud = 64, kPad = 20;

@implementation SGGamePane {
    UIView *_wash;
    CAGradientLayer *_washLayer;
    UIView *_backdrop;
    UIButton *_close;
    UIView *_start;
    SGGameArtView *_hero;
    UILabel *_name, *_line;
    SGGamePlate *_plate;
    UIView *_plateSeparator;
    SGGameRow *_bestRow, *_playlistRow;
    UIView *_accessory;
    UIButton *_play;
    UIView *_hud;
    UILabel *_roundCaption, *_scoreCaption, *_clockCaption;
    SGGameNumber *_roundNumber, *_scoreNumber, *_clockNumber;
    NSTimer *_clockTimer;
    UIView *_result;
    SGGameArtView *_medal;
    UILabel *_resultTitle, *_resultUnit;
    SGGameNumber *_resultNumber;
    SGGamePlate *_resultPlate;
    NSArray<SGGameRow *> *_resultRows;
    NSArray<UIView *> *_resultSeparators;
    UIButton *_again, *_done;
    SGGameMusic *_music;
    SGGameAudioWatch *_watch;
    BOOL _playing;
    BOOL _appeared;
}

- (BOOL)isPlaying {
    return _playing;
}

- (instancetype)initWithDeck:(SGGameDeck *)deck source:(UIView *)source {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _deck = deck;
    _source = source;
    _score = 0;
    _round = 1;
    _clockSeconds = 0;
    self.modalPresentationStyle = UIModalPresentationOverFullScreen;
    self.modalTransitionStyle = UIModalTransitionStyleCrossDissolve;
    return self;
}

- (void)dealloc {
    [_clockTimer invalidate];
}

+ (SGGameKind)game {
    return SGGameKindCover;
}

- (NSString *)instructions {
    return SGGameLine([self.class game]);
}

- (NSInteger)rounds {
    return SGGameRounds([self.class game]);
}

- (BOOL)lowerIsBetter {
    return SGGameLowerIsBetter([self.class game]);
}

- (NSInteger)maximumScore {
    return SGGameMaximumScore([self.class game]);
}

- (NSString *)scoreVariant {
    return [self lowerIsBetter] ? @"moves" : @"points";
}

- (NSString *)scoreArt {
    return [self lowerIsBetter] ? @"arrow.left.arrow.right" : @"star.fill";
}

- (BOOL)usesAudio {
    return NO;
}

- (UIView *)makeBoard {
    return nil;
}

- (void)layoutBoard:(UIView *)board inStage:(CGRect)stage {
    board.frame = stage;
}

- (void)startPlay {
}

- (void)stopPlay {
}

- (UIView *)startAccessory {
    return nil;
}

- (void)startChoiceChanged {
}

- (NSArray<SGGameStat *> *)resultStats {
    return @[];
}

#pragma mark - building

- (UILabel *)labelWithSize:(CGFloat)size color:(UIColor *)color lines:(NSInteger)lines {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:UIFontWeightMedium];
    label.textColor = color;
    label.numberOfLines = lines;
    label.textAlignment = NSTextAlignmentCenter;
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.view.accessibilityViewIsModal = YES;

    _wash = [UIView new];
    _wash.userInteractionEnabled = NO;
    _washLayer = [CAGradientLayer layer];
    _washLayer.colors = @[(id)[UIColor colorWithWhite:0.16 alpha:1].CGColor, (id)UIColor.blackColor.CGColor];
    [_wash.layer addSublayer:_washLayer];
    [self.view addSubview:_wash];

    _backdrop = [UIView new];
    _backdrop.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    [self.view addSubview:_backdrop];

    _close = [UIButton buttonWithType:UIButtonTypeSystem];
    [_close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    _close.tintColor = SGRPrimary();
    _close.accessibilityLabel = @"Close";
    [_close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_close];

    _name = [self labelWithSize:30 color:SGRPrimary() lines:2];
    _name.font = [UIFont systemFontOfSize:30 weight:UIFontWeightBold];
    _line = [self labelWithSize:15 color:SGRSecondary() lines:3];

    _hero = [[SGGameArtView alloc] initWithName:SGGameSymbol([self.class game])];
    _hero.grounded = YES;

    _plate = [SGGamePlate new];
    _plateSeparator = [UIView new];
    _plateSeparator.backgroundColor = SGRHairline();
    _bestRow = [[SGGameRow alloc] initWithArt:@"trophy.fill"];
    _bestRow.titleLabel.text = @"Best";
    _playlistRow = [[SGGameRow alloc] initWithArt:@"music.note.list"];
    _playlistRow.titleLabel.text = _deck.name ?: @"This playlist";
    _playlistRow.detailLabel.text = [NSString stringWithFormat:@"%lu songs", (unsigned long)_deck.songs.count];
    [_plate addSubview:_bestRow];
    [_plate addSubview:_plateSeparator];
    [_plate addSubview:_playlistRow];
    NSInteger best = SGGameBest([self.class game]);
    [_bestRow.value setText:best == NSIntegerMin ? @"-" : [NSString stringWithFormat:@"%ld", (long)best] animated:NO];
    _name.text = SGGameName([self.class game]);
    _line.text = [self instructions];

    _play = [UIButton buttonWithType:UIButtonTypeSystem];
    _play.backgroundColor = SGRAccent();
    [_play setTitle:@"Play" forState:UIControlStateNormal];
    [_play setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    _play.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _play.layer.cornerRadius = 26;
    _play.layer.cornerCurve = kCACornerCurveContinuous;
    [_play addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];
    _accessory = [self startAccessory];
    if (_accessory) {
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(startChoiceChanged)];
        [_accessory addGestureRecognizer:tap];
    }

    _start = [UIView new];
    for (UIView *view in @[_hero, _name, _line, _plate, _play]) [_start addSubview:view];
    if (_accessory) [_start addSubview:_accessory];
    [self.view addSubview:_start];

    _roundCaption = [self labelWithSize:11 color:SGRTertiary() lines:1];
    _scoreCaption = [self labelWithSize:11 color:SGRTertiary() lines:1];
    _clockCaption = [self labelWithSize:11 color:SGRTertiary() lines:1];
    _roundCaption.text = @"ROUND";
    _scoreCaption.text = [self scoreVariant].uppercaseString;
    _clockCaption.text = @"TIME";
    _roundNumber = [SGGameNumber new];
    _scoreNumber = [SGGameNumber new];
    _clockNumber = [SGGameNumber new];
    _hud = [UIView new];
    for (UIView *view in @[_roundCaption, _roundNumber, _scoreCaption, _scoreNumber, _clockCaption, _clockNumber]) [_hud addSubview:view];
    _hud.hidden = YES;
    [self.view addSubview:_hud];

    _board = [self makeBoard];
    if (_board) [self.view addSubview:_board];

    // The result card.
    _result = [UIView new];
    _result.backgroundColor = [UIColor colorWithWhite:0 alpha:0.85];
    _result.hidden = YES;
    _resultPlate = [SGGamePlate new];
    _medal = [[SGGameArtView alloc] initWithName:@"trophy.fill"];
    _resultTitle = [self labelWithSize:15 color:SGRSecondary() lines:1];
    _resultTitle.text = @"You scored";
    _resultNumber = [SGGameNumber new];
    _resultNumber.font = [UIFont monospacedDigitSystemFontOfSize:56 weight:UIFontWeightBold];
    _resultUnit = [self labelWithSize:13 color:SGRTertiary() lines:1];
    _resultUnit.text = [self scoreVariant];
    _again = [UIButton buttonWithType:UIButtonTypeSystem];
    [_again setTitle:@"Play again" forState:UIControlStateNormal];
    [_again setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    _again.backgroundColor = SGRAccent();
    _again.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _again.layer.cornerRadius = 22;
    _again.layer.cornerCurve = kCACornerCurveContinuous;
    [_again addTarget:self action:@selector(againTapped) forControlEvents:UIControlEventTouchUpInside];
    _done = [UIButton buttonWithType:UIButtonTypeSystem];
    [_done setTitle:@"Done" forState:UIControlStateNormal];
    [_done setTitleColor:SGRPrimary() forState:UIControlStateNormal];
    _done.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];
    [_done addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *view in @[_resultPlate, _resultTitle, _resultNumber, _resultUnit, _again, _done]) [_result addSubview:view];
    [_resultPlate addSubview:_medal];
    [self.view addSubview:_result];

    if ([self usesAudio]) {
        _music = [[SGGameMusic alloc] initWithContext:_deck.contextURI];
        _watch = [SGGameAudioWatch new];
    }
    [self showRound:NO];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    _appeared = YES;
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [self stopClock];
    [self stopPlay];
}

#pragma mark - layout

- (CGRect)stageRect {
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat top = safe.top + kHeader + kHud;
    return CGRectMake(kPad, top, self.view.bounds.size.width - kPad * 2,
                      MAX(0, self.view.bounds.size.height - top - safe.bottom - kPad));
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat width = self.view.bounds.size.width, height = self.view.bounds.size.height;
    _wash.frame = self.view.bounds;
    _washLayer.frame = _wash.bounds;
    _backdrop.frame = self.view.bounds;
    _close.frame = CGRectMake(width - safe.right - 52, safe.top + 4, 44, 44);

    _hud.frame = CGRectMake(kPad, safe.top + kHeader, width - kPad * 2, kHud);
    CGFloat third = _hud.bounds.size.width / 3;
    for (NSInteger i = 0; i < 3; i++) {
        UILabel *caption = @[_roundCaption, _scoreCaption, _clockCaption][i];
        SGGameNumber *number = @[_roundNumber, _scoreNumber, _clockNumber][i];
        caption.frame = CGRectMake(third * i, 0, third, 14);
        number.frame = CGRectMake(third * i, 16, third, 30);
    }

    CGRect stage = [self stageRect];
    _start.frame = CGRectMake(0, safe.top + kHeader, width, height - safe.top - kHeader - safe.bottom);
    CGFloat startWidth = MIN(width - kPad * 2, 420);
    CGFloat x = (width - startWidth) / 2, y = 8;
    _hero.frame = CGRectMake(x + (startWidth - 96) / 2, y, 96, 96);
    y += 96 + 16;
    _name.frame = CGRectMake(x, y, startWidth, 72);
    y += 72;
    _line.frame = CGRectMake(x, y, startWidth, 60);
    y += 60 + 12;
    _plate.frame = CGRectMake(x, y, startWidth, 56 + 56 + 8);
    _bestRow.frame = CGRectMake(12, 4, startWidth - 24, 56);
    _plateSeparator.frame = CGRectMake(56, 60, startWidth - 56 - 12, 1);
    _playlistRow.frame = CGRectMake(12, 64, startWidth - 24, 56);
    y += _plate.bounds.size.height + 20;
    if (_accessory) {
        _accessory.frame = CGRectMake(x, y, startWidth, 48);
        y += 48 + 8;
    }
    _play.frame = CGRectMake(x + (startWidth - 180) / 2, y, 180, 52);

    if (_board) [self layoutBoard:_board inStage:stage];

    _result.frame = self.view.bounds;
    CGFloat cardWidth = MIN(width - kPad * 2, 420);
    CGFloat cardHeight = 470;
    _resultPlate.frame = CGRectMake((width - cardWidth) / 2, (height - cardHeight) / 2, cardWidth, cardHeight);
    _medal.frame = CGRectMake((cardWidth - 72) / 2, 28, 72, 72);
    _resultTitle.frame = CGRectMake(0, 116, cardWidth, 20);
    _resultNumber.frame = CGRectMake(20, 136, cardWidth - 40, 68);
    _resultUnit.frame = CGRectMake(0, 204, cardWidth, 18);
    CGFloat rowY = 236;
    for (NSInteger i = 0; i < (NSInteger)_resultRows.count; i++) {
        _resultRows[i].frame = CGRectMake(24, rowY, cardWidth - 48, 32);
        rowY += 32;
    }
    _again.frame = CGRectMake(24, cardHeight - 108, cardWidth - 48, 44);
    _done.frame = CGRectMake(24, cardHeight - 56, cardWidth - 48, 36);
}

#pragma mark - the run

- (void)setScore:(NSInteger)score animated:(BOOL)animated {
    _score = score;
    [_scoreNumber setValue:score animated:animated];
}

- (void)setRound:(NSInteger)round animated:(BOOL)animated {
    _round = round;
    NSString *text = [NSString stringWithFormat:@"%ld/%ld", (long)MIN(round, [self rounds]), (long)[self rounds]];
    [_roundNumber setText:text animated:animated];
}

- (void)showRound:(BOOL)animated {
    [self setRound:_round animated:animated];
    [self setScore:_score animated:animated];
}

- (void)playTapped {
    _start.hidden = YES;
    _hud.hidden = NO;
    _result.hidden = YES;
    _playing = YES;
    _score = 0;
    _round = 1;
    [self showRound:NO];
    [self startClock];
    [self startPlay];
}

- (void)startClock {
    [_clockTimer invalidate];
    _clockSeconds = 0;
    [_clockNumber setText:@"0:00" animated:NO];
    _clockTimer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(clockTick) userInfo:nil repeats:YES];
}

- (void)clockTick {
    _clockSeconds++;
    [_clockNumber setText:[NSString stringWithFormat:@"%ld:%02ld", (long)(_clockSeconds / 60), (long)(_clockSeconds % 60)] animated:NO];
}

- (void)stopClock {
    [_clockTimer invalidate];
    _clockTimer = nil;
}

- (void)award:(NSInteger)points {
    [self setScore:_score + points animated:YES];
}

- (void)nextRound {
    if (_round >= [self rounds]) {
        [self finish];
        return;
    }
    [self setRound:_round + 1 animated:YES];
    [self after:0.3 run:^{ [self startPlay]; }];
}

- (void)finish {
    [self finishRecording:YES];
}

- (void)finishRecording:(BOOL)record {
    _playing = NO;
    [self stopClock];
    [self stopPlay];
    NSInteger best = SGGameBest([self.class game]);
    BOOL newBest = record && SGGameRecordBest([self.class game], _score);
    [self showResult:_score best:best newBest:newBest];
}

- (void)showResult:(NSInteger)score best:(NSInteger)best newBest:(BOOL)newBest {
    for (SGGameRow *row in _resultRows) [row removeFromSuperview];
    for (UIView *separator in _resultSeparators) [separator removeFromSuperview];
    NSMutableArray *rows = [NSMutableArray array], *separators = [NSMutableArray array];
    NSMutableArray<SGGameStat *> *stats = [[self resultStats] mutableCopy] ?: [NSMutableArray array];
    [stats addObject:[SGGameStat statWithArt:@"trophy.fill" title:@"Best"
                                       value:best == NSIntegerMin ? @"-"
                                             : [NSString stringWithFormat:@"%ld%@" , (long)best,
                                                [self lowerIsBetter] ? @" moves" : @""]]];
    for (SGGameStat *stat in stats) {
        SGGameRow *row = [[SGGameRow alloc] initWithArt:stat.art];
        row.titleLabel.text = stat.title;
        row.detailLabel.text = nil;
        [row.value setText:stat.value animated:NO];
        [_resultPlate addSubview:row];
        [rows addObject:row];
    }
    _resultRows = rows;
    _resultSeparators = separators;
    [_resultNumber countTo:score duration:0.8 done:nil];
    _resultTitle.text = newBest ? @"New best" : @"You scored";
    _medal.name = newBest ? @"crown.fill" : @"trophy.fill";
    _result.hidden = NO;
    _result.alpha = 0;
    [UIView animateWithDuration:0.3 animations:^{ self->_result.alpha = 1; }];
    [self.view setNeedsLayout];
}

- (void)againTapped {
    _result.hidden = YES;
    [self playTapped];
}

- (void)closeTapped {
    _playing = NO;
    [self stopClock];
    [self stopPlay];
    if (self.presentingViewController) [self dismissViewControllerAnimated:YES completion:nil];
    else [self.navigationController popViewControllerAnimated:YES];
}

- (void)after:(NSTimeInterval)delay run:(void (^)(void))block {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), block);
}

@end
