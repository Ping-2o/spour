#import "SGStatsCells.h"
#import "SGStatsViews.h"
#import "SGStatsModels.h"
#import "SGStatsItem.h"
#import "SGStatsArtwork.h"
#import "Settings/SGPageStyle.h"

static UILabel *makeLabel(UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 1;
    return label;
}

static CGFloat textHeight(NSString *text, UIFont *font, CGFloat width) {
    if (!text.length) return 0;
    return ceil([text boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                               attributes:@{ NSFontAttributeName: font } context:nil].size.height);
}

#pragma mark - Bases

@implementation SGStatsCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.backgroundColor = UIColor.clearColor;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
        self.contentView.backgroundColor = SGCardBackground();
        self.contentView.layer.cornerRadius = 12;
        self.contentView.clipsToBounds = YES;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.contentView.frame = self.bounds;
}

@end

@implementation SGStatsListCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        self.backgroundColor = UIColor.clearColor;
        self.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.contentView.frame = self.bounds;
}

@end

#pragma mark - Note

@implementation SGStatsNoteCell {
    UILabel *_noteLabel;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _noteLabel = makeLabel([SGStatsNoteCell font], SGGrey());
        _noteLabel.numberOfLines = 0;
        [self.contentView addSubview:_noteLabel];
    }
    return self;
}

+ (UIFont *)font { return [UIFont systemFontOfSize:12]; }

+ (CGFloat)heightFor:(NSString *)note width:(CGFloat)width {
    return textHeight(note, [self font], width - 32) + 16;
}

- (void)setNote:(NSString *)note { _note = [note copy]; _noteLabel.text = note; [self setNeedsLayout]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _noteLabel.frame = CGRectInset(self.contentView.bounds, 16, 8);
}

@end

#pragma mark - Hero

@implementation SGStatsHeroCell {
    UIImageView *_cover;
    UIImageView *_dissolve;
    UILabel *_caption;
    UILabel *_total;
    UILabel *_line;
    UIColor *_field;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _cover = [[UIImageView alloc] init];
        _cover.contentMode = UIViewContentModeScaleAspectFill;
        _cover.clipsToBounds = YES;
        _dissolve = [[UIImageView alloc] init];
        _dissolve.contentMode = UIViewContentModeScaleAspectFill;
        _dissolve.clipsToBounds = YES;
        _caption = makeLabel([SGStatsHeroCell captionFont], SGGrey());
        _total = makeLabel([SGStatsHeroCell totalFont], UIColor.whiteColor);
        _line = makeLabel([SGStatsHeroCell lineFont], SGGrey());
        _total.userInteractionEnabled = YES;
        [_total addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapTotal)]];
        for (UIView *view in @[ _cover, _dissolve, _caption, _total, _line ]) [self.contentView addSubview:view];
    }
    return self;
}

- (void)showCover:(UIImage *)cover dissolve:(UIImage *)dissolve field:(UIColor *)field animated:(BOOL)animated {
    _field = field;
    _dissolve.image = dissolve ?: cover;
    if (!animated) {
        _cover.image = cover;
        _dissolve.alpha = 0;
        return;
    }
    _dissolve.alpha = 1;
    [UIView animateWithDuration:0.4 animations:^{
        self->_cover.image = cover;
    } completion:^(BOOL done) {
        self->_dissolve.alpha = 0;
    }];
}

- (void)showCaption:(NSString *)caption total:(NSString *)total line:(NSString *)line {
    _caption.text = caption;
    _total.text = total;
    _line.text = line;
    [_caption sizeToFit];
    [_total sizeToFit];
    [_line sizeToFit];
    [self setNeedsLayout];
}

- (void)tapTotal { if (self.totalTapped) self.totalTapped(); }

- (BOOL)accessibilityActivate { [self tapTotal]; return YES; }

+ (UIFont *)captionFont { return [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold]; }
+ (UIFont *)totalFont { return [UIFont systemFontOfSize:30 weight:UIFontWeightHeavy]; }
+ (UIFont *)lineFont { return [UIFont systemFontOfSize:12]; }
+ (CGFloat)coverHeightFor:(CGFloat)width { return MIN(140, MAX(84, width * 0.3)); }
+ (CGFloat)textHeight { return 64; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.contentView.bounds;
    CGFloat side = [SGStatsHeroCell coverHeightFor:CGRectGetWidth(bounds)];
    _cover.frame = CGRectMake(16, 14, side, side);
    _cover.layer.cornerRadius = 10;
    _dissolve.frame = _cover.frame;
    _dissolve.layer.cornerRadius = 10;
    CGFloat x = CGRectGetMaxX(_cover.frame) + 16;
    CGFloat width = CGRectGetWidth(bounds) - x - 16;
    _caption.frame = CGRectMake(x, 18, width, 16);
    _total.frame = CGRectMake(x, 36, width, 38);
    _line.frame = CGRectMake(x, 76, width, 16);
}

@end

#pragma mark - Facts

@implementation SGStatsFactsCell {
    NSMutableArray<UILabel *> *_numbers;
    NSMutableArray<UILabel *> *_captions;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _numbers = [NSMutableArray array];
        _captions = [NSMutableArray array];
    }
    return self;
}

- (void)showNumbers:(NSArray<NSString *> *)numbers captions:(NSArray<NSString *> *)captions colors:(NSArray<UIColor *> *)colors {
    for (UILabel *label in _numbers) [label removeFromSuperview];
    for (UILabel *label in _captions) [label removeFromSuperview];
    [_numbers removeAllObjects];
    [_captions removeAllObjects];
    for (NSInteger i = 0; i < (NSInteger)numbers.count; i++) {
        UILabel *number = makeLabel([SGStatsFactsCell numberFont], i < (NSInteger)colors.count ? colors[(NSUInteger)i] : UIColor.whiteColor);
        number.text = numbers[(NSUInteger)i];
        number.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:number];
        [_numbers addObject:number];
        UILabel *caption = makeLabel([SGStatsFactsCell captionFont], SGGrey());
        caption.text = i < (NSInteger)captions.count ? captions[(NSUInteger)i] : nil;
        caption.textAlignment = NSTextAlignmentCenter;
        [self.contentView addSubview:caption];
        [_captions addObject:caption];
    }
    [self setNeedsLayout];
}

+ (UIFont *)numberFont { return [UIFont systemFontOfSize:22 weight:UIFontWeightBold]; }
+ (UIFont *)captionFont { return [UIFont systemFontOfSize:10 weight:UIFontWeightMedium]; }
+ (CGFloat)height { return 74; }

- (void)layoutSubviews {
    [super layoutSubviews];
    NSInteger count = MAX((NSInteger)1, (NSInteger)_numbers.count);
    CGFloat width = CGRectGetWidth(self.contentView.bounds) / count;
    for (NSInteger i = 0; i < (NSInteger)_numbers.count; i++) {
        _numbers[(NSUInteger)i].frame = CGRectMake(width * i, 14, width, 30);
        _captions[(NSUInteger)i].frame = CGRectMake(width * i, 44, width, 14);
    }
}

@end

#pragma mark - Streaks

@implementation SGStatsStreaksCell {
    UILabel *_current;
    UIView *_line;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _current = makeLabel([SGStatsStreaksCell numberFont], UIColor.whiteColor);
        _line = [UIView new];
        _line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
        [self.contentView addSubview:_current];
        [self.contentView addSubview:_line];
    }
    return self;
}

- (void)showCurrent:(NSInteger)current best:(NSInteger)best {
    _current.text = [NSString stringWithFormat:@"%ld days now · best %ld", (long)current, (long)best];
    [self setNeedsLayout];
}

+ (UIFont *)numberFont { return [UIFont systemFontOfSize:18 weight:UIFontWeightBold]; }
+ (UIFont *)captionFont { return [UIFont systemFontOfSize:12]; }
+ (CGFloat)height { return 56; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _current.frame = CGRectMake(16, 16, CGRectGetWidth(self.contentView.bounds) - 32, 24);
    _line.frame = CGRectMake(16, 47, CGRectGetWidth(self.contentView.bounds) - 32, 1);
}

@end

#pragma mark - Clock

@implementation SGStatsClockCell {
    SGStatsClockView *_clock;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _clock = [[SGStatsClockView alloc] initWithFrame:CGRectZero];
        [self.contentView addSubview:_clock];
    }
    return self;
}

- (void)showHours:(NSArray<NSNumber *> *)hours { _clock.hours = hours; }

+ (UIFont *)captionFont { return [UIFont systemFontOfSize:12]; }
+ (CGFloat)height { return 96; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _clock.frame = CGRectInset(self.contentView.bounds, 16, 10);
}

@end

#pragma mark - Controls

@implementation SGStatsControlsCell

- (void)setControls:(SGStatsControls *)controls {
    [_controls removeFromSuperview];
    _controls = controls;
    if (controls) [self.contentView addSubview:controls];
    [self setNeedsLayout];
}

+ (CGFloat)height { return 48; }

- (void)layoutSubviews {
    [super layoutSubviews];
    self.controls.frame = CGRectInset(self.contentView.bounds, 16, 6);
}

@end

#pragma mark - Chart title

@interface SGStatsChartTitleCell ()
@property (nonatomic, readwrite) UILabel *title;
@property (nonatomic, readwrite) UILabel *caption;
@end

@implementation SGStatsChartTitleCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _title = makeLabel([SGStatsChartTitleCell titleFont], UIColor.whiteColor);
        _caption = makeLabel([SGStatsChartTitleCell captionFont], SGGrey());
        [self.contentView addSubview:_title];
        [self.contentView addSubview:_caption];
    }
    return self;
}

+ (UIFont *)titleFont { return [UIFont systemFontOfSize:20 weight:UIFontWeightBold]; }
+ (UIFont *)captionFont { return [UIFont systemFontOfSize:12]; }
+ (CGFloat)height { return 64; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _title.frame = CGRectMake(16, 12, CGRectGetWidth(self.contentView.bounds) - 32, 26);
    _caption.frame = CGRectMake(16, 38, CGRectGetWidth(self.contentView.bounds) - 32, 16);
}

@end

#pragma mark - Chart note

@implementation SGStatsChartNoteCell {
    UILabel *_noteLabel;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _noteLabel = makeLabel([SGStatsChartNoteCell font], SGGrey());
        _noteLabel.numberOfLines = 0;
        [self.contentView addSubview:_noteLabel];
    }
    return self;
}

+ (UIFont *)font { return [UIFont systemFontOfSize:12]; }
+ (CGFloat)heightFor:(NSString *)note width:(CGFloat)width { return textHeight(note, [self font], width - 32) + 12; }
- (void)setNote:(NSString *)note { _note = [note copy]; _noteLabel.text = note; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _noteLabel.frame = CGRectInset(self.contentView.bounds, 16, 6);
}

@end

#pragma mark - Chart

@implementation SGStatsChartCell {
    SGStatsBarsView *_bars;
    UILabel *_left;
    UILabel *_right;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _bars = [[SGStatsBarsView alloc] initWithFrame:CGRectZero];
        _left = makeLabel([SGStatsChartCell headerFont], SGGrey());
        _right = makeLabel([SGStatsChartCell headerFont], SGGrey());
        _right.textAlignment = NSTextAlignmentRight;
        [self.contentView addSubview:_left];
        [self.contentView addSubview:_right];
        [self.contentView addSubview:_bars];
    }
    return self;
}

- (SGStatsBarsView *)bars { return _bars; }
- (UILabel *)left { return _left; }
- (UILabel *)right { return _right; }

+ (UIFont *)headerFont { return [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold]; }
+ (CGFloat)height { return 132; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.contentView.bounds);
    _left.frame = CGRectMake(16, 8, width / 2 - 16, 14);
    _right.frame = CGRectMake(width / 2, 8, width / 2 - 16, 14);
    _bars.frame = CGRectMake(16, 26, width - 32, [SGStatsChartCell height] - 36);
}

@end

#pragma mark - Rank

@implementation SGStatsRankCell {
    UILabel *_place;
    UILabel *_name;
    UILabel *_detail;
    UILabel *_run;
    UIView *_round;
    BOOL _last;
    SGStatsArtwork *_art;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _place = makeLabel([SGStatsRankCell placeFont], SGGrey());
        _name = makeLabel([SGStatsRankCell nameFont], UIColor.whiteColor);
        _detail = makeLabel([SGStatsRankCell detailFont], SGGrey());
        _run = makeLabel([SGStatsRankCell runFont], SGGreen());
        _round = [UIView new];
        _round.layer.cornerRadius = 20;
        _round.clipsToBounds = YES;
        _art = [[SGStatsArtwork alloc] initWithFrame:CGRectZero];
        [_round addSubview:_art];
        for (UIView *view in @[ _place, _round, _name, _detail, _run ]) [self.contentView addSubview:view];
    }
    return self;
}

- (void)showItem:(SGStatsItem *)item place:(NSInteger)place compared:(BOOL)compared round:(BOOL)round run:(NSString *)run last:(BOOL)last {
    _last = last;
    _place.text = [NSString stringWithFormat:@"%ld", (long)place];
    _name.text = item.title;
    NSString *move = !compared || item.previousPlace <= 0 ? (compared ? @"NEW" : @"") : item.previousPlace > place ? [NSString stringWithFormat:@"↓%lld", item.previousPlace - place] : item.previousPlace < place ? [NSString stringWithFormat:@"↑%lld", place - item.previousPlace] : @"–";
    _detail.text = [NSString stringWithFormat:@"%lld plays · %@ %@", item.plays, SGStatsDurationText(item.ms, NO), move];
    _run.text = run;
    [_art showItem:item side:20];
    _round.hidden = !round;
}

+ (UIFont *)placeFont { return [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightBold]; }
+ (UIFont *)moveFont { return [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold]; }
+ (UIFont *)nameFont { return [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; }
+ (UIFont *)detailFont { return [UIFont systemFontOfSize:11]; }
+ (UIFont *)runFont { return [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold]; }
+ (CGFloat)heightWithRun:(BOOL)run { return run ? 58 : 52; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.contentView.bounds);
    _place.frame = CGRectMake(16, 0, 24, CGRectGetHeight(self.contentView.bounds));
    _round.frame = CGRectMake(46, (CGRectGetHeight(self.contentView.bounds) - 40) / 2, 40, 40);
    _art.frame = _round.bounds;
    _name.frame = CGRectMake(96, 8, width - 112, 20);
    _detail.frame = CGRectMake(96, 28, width - 112, 14);
    _run.frame = CGRectMake(96, 42, width - 112, 12);
}

@end

#pragma mark - Row

@implementation SGStatsRowCell {
    SGStatsArtwork *_artwork;
    UIView *_line;
    UILabel *_place;
    UILabel *_name;
    UILabel *_detail;
    BOOL _last;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _artwork = [[SGStatsArtwork alloc] initWithFrame:CGRectZero];
        _place = makeLabel([SGStatsRowCell detailFont], SGGrey());
        _name = makeLabel([SGStatsRowCell nameFont], UIColor.whiteColor);
        _detail = makeLabel([SGStatsRowCell detailFont], SGGrey());
        _line = [UIView new];
        _line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        for (UIView *view in @[ _artwork, _place, _name, _detail, _line ]) [self.contentView addSubview:view];
    }
    return self;
}

- (void)showItem:(SGStatsItem *)item place:(NSInteger)place last:(BOOL)last {
    _last = last;
    _place.text = [NSString stringWithFormat:@"%ld", (long)place];
    _name.text = item.title;
    _detail.text = item.subtitle.length ? [NSString stringWithFormat:@"%@ · %lld plays", item.subtitle, item.plays] : [NSString stringWithFormat:@"%lld plays", item.plays];
    [_artwork showItem:item side:8];
}

+ (UIFont *)nameFont { return [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]; }
+ (UIFont *)detailFont { return [UIFont systemFontOfSize:11]; }
+ (CGFloat)height { return 60; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.contentView.bounds);
    _place.frame = CGRectMake(16, 0, 20, CGRectGetHeight(self.contentView.bounds));
    _artwork.frame = CGRectMake(42, 10, 40, 40);
    _name.frame = CGRectMake(94, 10, width - 110, 20);
    _detail.frame = CGRectMake(94, 30, width - 110, 14);
    _line.frame = _last ? CGRectZero : CGRectMake(94, 51, width - 110, 1);
}

@end

#pragma mark - Shelf

@implementation SGStatsShelfCell {
    NSMutableArray<SGStatsTile *> *_tiles;
    NSMutableArray<NSString *> *_shownTitles;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if ((self = [super initWithStyle:style reuseIdentifier:identifier])) {
        _tiles = [NSMutableArray array];
        _shownTitles = [NSMutableArray array];
        _round = YES;
    }
    return self;
}

- (void)showItems:(NSArray<SGStatsItem *> *)items {
    for (SGStatsTile *tile in _tiles) [tile removeFromSuperview];
    [_tiles removeAllObjects];
    [_shownTitles removeAllObjects];
    for (SGStatsItem *item in items) {
        SGStatsTile *tile = [[SGStatsTile alloc] initWithFrame:CGRectZero];
        tile.item = item;
        tile.round = self.round;
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:tile];
        [_tiles addObject:tile];
        [_shownTitles addObject:item.title ?: @""];
    }
    [self setNeedsLayout];
}

- (void)tapped:(SGStatsTile *)tile {
    if (self.opened) self.opened(tile.item);
}

- (void)setRound:(BOOL)round { _round = round; for (SGStatsTile *tile in _tiles) tile.round = round; [self setNeedsLayout]; }

+ (UIFont *)nameFont { return [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold]; }
+ (UIFont *)detailFont { return [UIFont systemFontOfSize:10]; }
+ (CGFloat)sideRound:(BOOL)round { return 120; }
+ (CGFloat)heightRound:(BOOL)round { return [self sideRound:round] + 36; }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = CGRectGetHeight(self.contentView.bounds);
    CGFloat side = height - 32;
    CGFloat x = 16;
    for (SGStatsTile *tile in _tiles) {
        tile.frame = CGRectMake(x, 16, side, side + 24);
        x += side + 12;
    }
}

@end

#pragma mark - Tile

@implementation SGStatsTile {
    SGStatsArtwork *_artwork;
    UILabel *_name;
    UILabel *_detailLabel;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _artwork = [[SGStatsArtwork alloc] initWithFrame:CGRectZero];
        _name = makeLabel([SGStatsShelfCell nameFont], UIColor.whiteColor);
        _name.textAlignment = NSTextAlignmentCenter;
        _detailLabel = makeLabel([SGStatsShelfCell detailFont], SGGrey());
        _detailLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_artwork];
        [self addSubview:_name];
        [self addSubview:_detailLabel];
    }
    return self;
}

- (void)setItem:(SGStatsItem *)item {
    _item = item;
    _name.text = item.title;
    _detailLabel.text = [NSString stringWithFormat:@"%lld plays", item.plays];
    [_artwork showItem:item side:self.round ? 30 : 8];
}

- (SGStatsArtwork *)artwork { return _artwork; }
- (UILabel *)name { return _name; }
- (NSString *)detail { return _detailLabel.text; }
- (void)setRound:(BOOL)round { _round = round; [_artwork showItem:self.item side:round ? 30 : 8]; [self setNeedsLayout]; }

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6 : 1;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat side = width;
    _artwork.frame = CGRectMake(0, 0, side, side);
    _name.frame = CGRectMake(-8, side + 4, width + 16, 14);
    _detailLabel.frame = CGRectMake(-8, side + 18, width + 16, 12);
}

@end
