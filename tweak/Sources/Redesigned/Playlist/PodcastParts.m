// The podcast area's own views and models (PodcastParts.h), in Chroma's shapes.
//
// Nothing here hooks Spotify. Each body is rebuilt from the class name, its members and the strings
// around it (01-core-dylib-members.md), since the Chroma binary gives member lists and no code.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/SpeedPitch.h"
#import "Podcast.h"
#import "PodcastParts.h"

#pragma mark - the date line

@implementation SGRPodcastDateLine {
    UIFont *_font;
}

- (void)setText:(NSString *)text {
    _text = [text copy];
    [self invalidateIntrinsicContentSize];
    [self setNeedsDisplay];
}

- (void)setFont:(UIFont *)font {
    _font = font;
    [self invalidateIntrinsicContentSize];
    [self setNeedsDisplay];
}

- (void)setColor:(UIColor *)color {
    _color = color;
    [self setNeedsDisplay];
}

- (UIFont *)font {
    return _font ?: [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
}

- (CGSize)intrinsicContentSize {
    if (!_text.length) return CGSizeZero;
    CGSize size = [_text sizeWithAttributes:@{NSFontAttributeName: self.font}];
    return CGSizeMake(ceil(size.width), ceil(size.height));
}

// The line is drawn rather than put in a label so a row can align it by its baseline with the text
// beside it; truncation is the only layout it needs.
- (void)drawRect:(CGRect)rect {
    if (!_text.length) return;
    NSMutableParagraphStyle *style = [NSMutableParagraphStyle new];
    style.lineBreakMode = NSLineBreakByTruncatingTail;
    [_text drawInRect:self.bounds withAttributes:@{
        NSFontAttributeName: self.font,
        NSForegroundColorAttributeName: _color ?: SGRSecondary(),
        NSParagraphStyleAttributeName: style,
    }];
}

@end

#pragma mark - the keeper

@implementation SGRPodcastKeeper

- (void)setView:(UIView *)view {
    if (_view == view) return;
    [self stop];
    _view = view;
    [self start];
}

- (void)setKeyPath:(NSString *)keyPath {
    if (_keyPath == keyPath || [_keyPath isEqualToString:keyPath]) return;
    [self stop];
    _keyPath = [keyPath copy];
    [self start];
}

- (void)start {
    if (!_view || !_keyPath.length) return;
    [_view addObserver:self forKeyPath:_keyPath options:NSKeyValueObservingOptionInitial | NSKeyValueObservingOptionNew context:NULL];
}

- (void)stop {
    if (!_view || !_keyPath.length) return;
    @try {
        [_view removeObserver:self forKeyPath:_keyPath];
    } @catch (__unused NSException *exception) {
    }
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context == NULL && object == _view && [keyPath isEqualToString:_keyPath]) {
        _on = [change[NSKeyValueChangeNewKey] boolValue];
        return;
    }
    [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
}

- (void)dealloc {
    [self stop];
}

@end

#pragma mark - the pill

@implementation SGRPodcastPill

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;
    self.layer.cornerCurve = kCACornerCurveContinuous;

    _track = [CALayer layer];
    _track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16].CGColor;
    [self.layer addSublayer:_track];

    _fill = [CALayer layer];
    _fill.backgroundColor = (SGRAccentColor() ?: UIColor.whiteColor).CGColor;
    [self.layer addSublayer:_fill];

    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"circle"]];
    _glyph.contentMode = UIViewContentModeScaleAspectFit;
    _glyph.tintColor = UIColor.whiteColor;
    [self addSubview:_glyph];

    _label = [UILabel new];
    _label.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
    _label.textColor = UIColor.whiteColor;
    _label.textAlignment = NSTextAlignmentRight;
    [self addSubview:_label];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat radius = CGRectGetHeight(bounds) / 2;
    _track.frame = bounds;
    _track.cornerRadius = radius;
    _fill.cornerRadius = radius;
    // The fill's width is the episode's progress, set by whoever configures the pill; its height and
    // corner follow the pill so it stays a capsule inside the track.
    CGRect fill = _fill.frame;
    fill.size.height = CGRectGetHeight(bounds);
    fill.origin.y = 0;
    _fill.frame = fill;

    CGFloat side = MIN(12, CGRectGetHeight(bounds) - 6);
    _glyph.frame = CGRectMake(6, (CGRectGetHeight(bounds) - side) / 2, side, side);
    CGFloat labelX = CGRectGetMaxX(_glyph.frame) + 4;
    _label.frame = CGRectMake(labelX, 0, MAX(0, CGRectGetWidth(bounds) - labelX - 6), CGRectGetHeight(bounds));
}

@end

#pragma mark - the row

@implementation SGRPodcastRowModel
@end

@implementation SGRPodcastRowOverlay

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;

    _date = [SGRPodcastDateLine new];
    _title = [self label:[UIFont systemFontOfSize:15 weight:UIFontWeightSemibold] color:UIColor.whiteColor lines:1];
    _desc = [self label:[UIFont systemFontOfSize:13 weight:UIFontWeightRegular] color:SGRSecondary() lines:2];
    _pill = [SGRPodcastPill new];
    for (UIView *view in @[_date, _title, _desc, _pill]) [self addSubview:view];

    _hairline = [CALayer layer];
    _hairline.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10].CGColor;
    [self.layer addSublayer:_hairline];
    return self;
}

- (UILabel *)label:(UIFont *)font color:(UIColor *)color lines:(NSInteger)lines {
    UILabel *label = [UILabel new];
    label.font = font;
    label.textColor = color;
    label.numberOfLines = lines;
    return label;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds), height = CGRectGetHeight(self.bounds);
    CGFloat pillWidth = 64;
    _date.frame = CGRectMake(0, 0, MAX(0, width - pillWidth - 12), 16);
    _pill.frame = CGRectMake(width - pillWidth, -1, pillWidth, 18);
    _title.frame = CGRectMake(0, 20, width, 20);
    _desc.frame = CGRectMake(0, 42, width, MAX(0, MIN(36, height - 42)));
    _hairline.frame = CGRectMake(0, height - 0.5, width, 0.5);
}

@end

#pragma mark - the settings preview

@implementation SGRPodcastSettingsPreview

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;

    _art = [UIView new];
    _art.backgroundColor = SGRNeutralField();
    _art.layer.cornerRadius = 12;
    _art.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_art];

    __weak typeof(self) weakSelf = self;
    _observer = [[NSNotificationCenter defaultCenter] addObserverForName:SGRFieldColorDidChangeNotification
                                                                 object:nil queue:NSOperationQueue.mainQueue
                                                             usingBlock:^(NSNotification *note) {
        UIColor *color = note.userInfo[@"color"];
        if (color) weakSelf.art.backgroundColor = color;
    }];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds));
    _art.frame = CGRectMake(round((CGRectGetWidth(self.bounds) - side) / 2),
                            round((CGRectGetHeight(self.bounds) - side) / 2), side, side);
}

- (void)dealloc {
    if (_observer) [[NSNotificationCenter defaultCenter] removeObserver:_observer];
}

@end

#pragma mark - sorting

@implementation SGRPodcastSortAnchor
@end

@implementation SGRPodcastSortAsk
@end

#pragma mark - speed

@implementation SGRPodcastSpeedWatcher

// The player has already changed when this arrives, so there is nothing to remember: an episode's URI,
// position, length and the speed the sound actually plays at are passed on with the transcript change,
// and whoever draws the lines re-times them. Chroma's class keeps no state either (its member dump
// lists no ivars).
- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSString *uri = SGURIString(state.track.URI) ?: @"";
    if (![uri containsString:@":episode:"] && ![uri containsString:@":show:"]) return;
    [[NSNotificationCenter defaultCenter] postNotificationName:SGPodcastTranscriptDidChangeNotification
                                                        object:nil
                                                      userInfo:@{
        @"speed": @(SGPlayerSpeed()),
        @"position": @(state.position),
        @"duration": @(state.duration),
        @"episode": uri,
    }];
}

@end

#pragma mark - the transcript

@implementation SGRTranscriptLine
@end

#pragma mark - the stage content

@implementation SGRPodcastStageContent {
    BOOL _chapters;
    UIView *_view;
    UITableView *_table;
    CAGradientLayer *_mask;
    UIEdgeInsets _band;
    NSArray *_lines;
    NSArray *_list;
    NSInteger _current;
    NSString *_episode;
    NSTimer *_timer;
    double _handUntil;
    BOOL _open;
    void (^_onBrowse)(NSInteger);
}

- (instancetype)initForChapters:(BOOL)chapters {
    if (!(self = [super init])) return nil;
    _chapters = chapters;
    _lines = @[];
    _list = @[];

    _view = [UIView new];
    _view.backgroundColor = UIColor.clearColor;

    _table = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    _table.dataSource = self;
    _table.delegate = self;
    _table.backgroundColor = UIColor.clearColor;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.rowHeight = 44;
    _table.showsVerticalScrollIndicator = NO;
    [_view addSubview:_table];

    _mask = [CAGradientLayer layer];
    _mask.colors = @[(id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor,
                     (id)UIColor.clearColor.CGColor];
    _mask.locations = @[@0, @0.85, @1];
    _table.layer.mask = _mask;
    return self;
}

- (UIView *)view {
    return _view;
}

- (void)placeTable {
    _table.frame = UIEdgeInsetsInsetRect(_view.bounds, _band);
}

- (void)layoutBand {
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _mask.frame = _table.bounds;
    [CATransaction commit];
}

- (void)setBand:(UIEdgeInsets)band duration:(NSTimeInterval)duration {
    _band = band;
    if (duration <= 0) {
        [self placeTable];
        [self layoutBand];
        return;
    }
    [UIView animateWithDuration:duration animations:^{ [self placeTable]; }];
    [self layoutBand];
}

- (void)realign {
    [self placeTable];
    [self layoutBand];
}

- (void)setControlsAway:(BOOL)away {
    _handUntil = away ? CACurrentMediaTime() + 2 : 0;
}

- (BOOL)holdsControls {
    return NO;
}

- (BOOL)hidesWhenIdle {
    return _open;
}

- (void)opened {
    _open = YES;
    [self reload];
    if (!_timer) {
        _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(tick) userInfo:nil repeats:YES];
    }
}

- (void)stageWillClose {
    _open = NO;
    [_timer invalidate];
    _timer = nil;
}

- (void)reload {
    [_table reloadData];
    [self layoutBand];
}

- (void)setLines:(NSArray *)lines {
    _lines = [lines copy] ?: @[];
    _list = _lines;
    [self reload];
}

- (NSArray *)lines {
    return _lines;
}

- (void)setList:(NSArray *)list {
    _list = [list copy] ?: @[];
    [self reload];
}

- (NSArray *)list {
    return _list;
}

- (void)setEpisode:(NSString *)episode {
    _episode = [episode copy];
    [self reload];
}

- (NSString *)episode {
    return _episode;
}

- (void)setCurrent:(NSInteger)current {
    if (_current == current) return;
    _current = current;
    [self sync:YES];
}

- (NSInteger)current {
    return _current;
}

// The line that is being said at `time`: the last one that has started. Transcript lines carry their
// start in seconds; a chapter's start is its first line's.
- (NSInteger)indexAt:(double)time {
    NSInteger found = 0;
    for (NSInteger i = 0; i < (NSInteger)_lines.count; i++) {
        id line = _lines[i];
        double start = 0;
        if ([line respondsToSelector:@selector(start)]) start = [[line valueForKey:@"start"] doubleValue];
        if (start > time) break;
        found = i;
    }
    return found;
}

// Follows the row the player is on, bringing it into view when it is off the table.
- (void)sync:(BOOL)animated {
    if (_list.count == 0 || _current < 0 || _current >= (NSInteger)_list.count) return;
    NSIndexPath *path = [NSIndexPath indexPathForRow:_current inSection:0];
    if ([_table indexPathForSelectedRow]) [_table deselectRowAtIndexPath:[_table indexPathForSelectedRow] animated:NO];
    if (![_table.indexPathsForVisibleRows containsObject:path]) {
        [_table scrollToRowAtIndexPath:path atScrollPosition:UITableViewScrollPositionMiddle animated:animated];
    }
}

- (void)follow:(NSInteger)index animated:(BOOL)animated {
    _current = index;
    [self sync:animated];
}

- (void)tick {
    if (!_open || CACurrentMediaTime() < _handUntil) return;
    [self sync:NO];
}

- (void)browseTo:(NSInteger)index {
    if (_onBrowse) _onBrowse(index);
}

- (void)setOnBrowse:(void (^)(NSInteger))onBrowse {
    _onBrowse = [onBrowse copy];
}

- (void (^)(NSInteger))onBrowse {
    return _onBrowse;
}

#pragma mark table

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_list.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    static NSString *const identifier = @"SGRPodcastStageCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:identifier];
        cell.backgroundColor = UIColor.clearColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
        cell.textLabel.textColor = UIColor.whiteColor;
        cell.textLabel.numberOfLines = 2;
        cell.detailTextLabel.textColor = SGRSecondary();
    }
    id line = _list[indexPath.row];
    NSString *speaker = [line respondsToSelector:@selector(speaker)] ? [line valueForKey:@"speaker"] : nil;
    NSString *text = [line respondsToSelector:@selector(text)] ? [line valueForKey:@"text"] : nil;
    cell.textLabel.text = text;
    if (_chapters && [line respondsToSelector:@selector(start)]) {
        NSInteger seconds = [[line valueForKey:@"start"] integerValue];
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%ld:%02ld", (long)(seconds / 60), (long)(seconds % 60)];
    } else {
        cell.detailTextLabel.text = speaker;
    }
    cell.contentView.alpha = indexPath.row == _current ? 1 : 0.6;
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [self browseTo:indexPath.row];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView {
    _handUntil = CACurrentMediaTime() + 4;
}

- (void)scrollViewDidEndDragging:(UIScrollView *)scrollView willDecelerate:(BOOL)decelerate {
    if (!decelerate) _handUntil = 0;
}

- (void)dealloc {
    [_timer invalidate];
}

@end

#pragma mark - the tab watch

static char kTabKeeperKey;

@implementation SGRPodcastTabWatch

// The row's own hidden flag, kept through SGRPodcastKeeper: when Spotify hides the row, the watch must
// not show it again just because the tabs are on. The keeper is kept by the watch, not as an ivar, so
// the class's members stay the two the dump has.
- (SGRPodcastKeeper *)keeper {
    SGRPodcastKeeper *keeper = objc_getAssociatedObject(self, &kTabKeeperKey);
    if (!keeper) {
        keeper = [SGRPodcastKeeper new];
        objc_setAssociatedObject(self, &kTabKeeperKey, keeper, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return keeper;
}

- (void)setHeading:(UIView *)heading {
    if (_heading == heading) return;
    _heading = heading;
    self.keeper.view = heading;
    self.keeper.keyPath = @"hidden";
    [self place:NO];
}

- (void)setLabels:(NSArray<UILabel *> *)labels {
    _labels = [labels copy] ?: @[];
    [self place:NO];
}

// The tabs row is hidden with alpha, never `hidden`: it sits inside one of Spotify's own stacks, where
// setting hidden on a view crashes (AGENTS.md).
- (void)place:(BOOL)animated {
    UIView *row = _heading;
    if (!row && _labels.count) row = [self commonAncestorOf:_labels];
    if (!row) return;
    BOOL on = SGEnabled(SGRKeyPodcastTabs) && !self.keeper.on;
    CGFloat alpha = on ? 1 : 0;
    if (row.alpha == alpha && row.userInteractionEnabled == on) return;
    void (^change)(void) = ^{
        row.alpha = alpha;
        row.userInteractionEnabled = on;
    };
    if (animated) [UIView animateWithDuration:0.2 animations:change];
    else change();
}

- (UIView *)commonAncestorOf:(NSArray *)views {
    UIView *first = views.firstObject;
    for (UIView *candidate = first.superview; candidate; candidate = candidate.superview) {
        BOOL all = YES;
        for (UIView *view in views) {
            if (![view isDescendantOfView:candidate]) { all = NO; break; }
        }
        if (all) return candidate;
    }
    return nil;
}

@end
