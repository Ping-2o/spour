#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Player.h"
#import "PlayerMini.h"
#import "PlayerStage.h"
#import "PlayerAdjust.h"
#import "PlayerBehind.h"
#import "PlayerTrackInfo.h"

static const CGFloat kChipHeight = 34, kChipGap = 8;

static SGRMiniControl controlFor(NSString *title) {
    if ([title isEqualToString:@"Transport"]) return SGRMiniControlTransport;
    if ([title isEqualToString:@"Shuffle"]) return SGRMiniControlShuffleRepeat;
    if ([title isEqualToString:@"Lyrics"]) return SGRMiniControlLyrics;
    if ([title isEqualToString:@"Queue"]) return SGRMiniControlQueue;
    if ([title isEqualToString:@"Like"]) return SGRMiniControlLike;
    return 0;
}

static SGRMiniControl storedControls(void) {
    NSInteger stored = (NSInteger)SGInt(SGRKeyMiniControls, -1);
    return stored < 0 ? (SGRMiniControlTransport | SGRMiniControlShuffleRepeat | SGRMiniControlLyrics | SGRMiniControlQueue | SGRMiniControlLike)
                      : (SGRMiniControl)stored;
}

@implementation SGRPlayerButtonChips {
    NSArray<NSArray<NSString *> *> *_rows;
    NSArray<NSString *> *_names;
    NSMutableArray<UIButton *> *_chips;
}

- (instancetype)initWithRows:(NSArray<NSArray<NSString *> *> *)rows names:(NSArray<NSString *> *)names {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _rows = [rows copy];
    _names = [names copy];
    _chips = [NSMutableArray array];
    return self;
}

- (void)show {
    if (_chips.count) return;
    SGRMiniControl shown = storedControls();
    NSInteger index = 0;
    for (NSArray<NSString *> *row in _rows) {
        for (NSString *title in row) {
            UIButton *chip = [UIButton buttonWithType:UIButtonTypeSystem];
            [chip setTitle:title forState:UIControlStateNormal];
            chip.titleLabel.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge);
            chip.layer.cornerRadius = kChipHeight / 2;
            chip.layer.cornerCurve = kCACornerCurveContinuous;
            chip.tag = index;
            chip.accessibilityLabel = index < (NSInteger)_names.count ? _names[index] : title;
            [chip addTarget:self action:@selector(chipTapped:) forControlEvents:UIControlEventTouchUpInside];
            [self setOn:(shown & controlFor(title)) != 0 forButton:chip];
            [self addSubview:chip];
            [_chips addObject:chip];
            index++;
        }
    }
    [self setNeedsLayout];
}

- (void)setOn:(BOOL)on forButton:(UIButton *)chip {
    chip.backgroundColor = on ? [SGRAccent() colorWithAlphaComponent:0.28] : [UIColor colorWithWhite:1 alpha:0.10];
    [chip setTitleColor:on ? SGRAccent() : SGRSecondary() forState:UIControlStateNormal];
    chip.selected = on;
}

- (void)setOn:(BOOL)on forChip:(NSString *)title {
    for (UIButton *chip in _chips) {
        if ([chip.titleLabel.text isEqualToString:title]) [self setOn:on forButton:chip];
    }
}

- (void)chipTapped:(UIButton *)chip {
    NSString *title = chip.titleLabel.text;
    SGRMiniControl bits = storedControls() ^ controlFor(title);
    SGSetInt(SGRKeyMiniControls, bits);
    [self setOn:(bits & controlFor(title)) != 0 forButton:chip];
    if (self.flipped) self.flipped(title);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat x = 0, y = 0, height = kChipHeight;
    for (UIButton *chip in _chips) {
        CGSize size = [chip sizeThatFits:CGSizeMake(CGFLOAT_MAX, height)];
        CGFloat width = size.width + 24;
        if (x + width > CGRectGetWidth(self.bounds) && x > 0) {
            x = 0;
            y += height + kChipGap;
        }
        chip.frame = CGRectMake(x, y, width, height);
        x += width + kChipGap;
    }
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(UIViewNoIntrinsicMetric, 2 * (kChipHeight + kChipGap));
}

@end

#pragma mark - the page

@interface SGRPlayerAdjustPage ()
- (void)showCovered;
@end

@implementation SGRPlayerAdjustPage

+ (instancetype)page {
    return [[self alloc] initWithTitle:@"Adjust player" intro:SGRestartNote sections:@[
        SGSection(nil, @[
            SGSwitchRow(@"Moving background", nil, SGRKeyPlayerMotion),
            SGSwitchRow(@"Stage thumb", @"The thumbnail on the cover", SGRKeyStageThumb),
            SGActionRow(@"Behind the artwork", @"The switches behind the cover", ^{ SGRBehindPresent(); }),
            SGActionRow(@"Track info", @"Tempo, key, mood, credits and the song map", ^{ SGRTrackInfoPresent(); }),
        ]),
    ] footer:@"The chips over the preview choose the mini player's buttons."];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self showCovered];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    self.showcase = nil;
    self.tableView.tableHeaderView = nil;
}

- (void)showCovered {
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width < 1) return;
    UIView *box = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 116)];
    SGRMiniPlayer *preview = [[SGRMiniPlayer alloc] initWithFrame:CGRectMake(SGRSideMargin, 8, width - 2 * SGRSideMargin, 56)];
    preview.userInteractionEnabled = NO;
    preview.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    preview.layer.cornerRadius = 28;
    preview.layer.cornerCurve = kCACornerCurveContinuous;
    [box addSubview:preview];

    SGRPlayerButtonChips *chips = [[SGRPlayerButtonChips alloc] initWithRows:@[@[@"Transport", @"Shuffle", @"Lyrics", @"Queue", @"Like"]]
                                                                      names:@[@"Transport buttons", @"Shuffle and repeat", @"Lyrics button", @"Queue button", @"Like button"]];
    chips.frame = CGRectMake(SGRSideMargin, 72, width - 2 * SGRSideMargin, 44);
    __weak SGRMiniPlayer *weakPreview = preview;
    chips.flipped = ^(NSString *title) {
        [weakPreview readSettings];
    };
    [chips show];
    [box addSubview:chips];
    self.showcase = box;
    self.tableView.tableHeaderView = box;
}

@end
