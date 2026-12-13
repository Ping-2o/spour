// The pieces every game's board is built from. See SGGameKit.h.
#import "Redesigned/Games/SGGameKit.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Player/PlayerState.h"

static const CGFloat kPressScale = 0.96;

void SGGameHaptic(NSInteger style) {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    UIImpactFeedbackGenerator *generator =
        [[UIImpactFeedbackGenerator alloc] initWithStyle:style == 2 ? UIImpactFeedbackStyleHeavy
                                               : (style == 1 ? UIImpactFeedbackStyleMedium : UIImpactFeedbackStyleLight)];
    [generator impactOccurred];
}

#pragma mark - plate

@implementation SGGamePlate

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _radius = 20;
    self.backgroundColor = SGRElevated(SGRNeutralField());
    self.layer.cornerCurve = kCACornerCurveContinuous;
    return self;
}

- (void)setRadius:(CGFloat)radius {
    _radius = radius;
    self.layer.cornerRadius = radius;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = _radius;
}

@end

#pragma mark - press

@implementation SGGamePress

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _pressedScale = kPressScale;
    return self;
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (![super beginTrackingWithTouch:touch withEvent:event]) return NO;
    [self dip:YES];
    if (!self.silent) SGGameHaptic(self.pressHaptic);
    return YES;
}

- (void)setHighlighted:(BOOL)highlighted {
    BOOL was = self.highlighted;
    [super setHighlighted:highlighted];
    if (was != highlighted) [self dip:highlighted];
}

- (void)dip:(BOOL)down {
    [UIView animateWithDuration:down ? 0.12 : 0.3 delay:0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.transform = down ? CGAffineTransformMakeScale(self.pressedScale, self.pressedScale) : CGAffineTransformIdentity;
    } completion:nil];
}

@end

#pragma mark - cover

@implementation SGGameCoverView {
    UIView *_clip;
    BOOL _shadowed;
    CGFloat _radius;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _radius = 12;
    _clip = [UIView new];
    _clip.clipsToBounds = YES;
    _clip.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_clip];
    _imageView = [UIImageView new];
    _imageView.contentMode = UIViewContentModeScaleAspectFill;
    _imageView.clipsToBounds = YES;
    [_clip addSubview:_imageView];
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.cornerRadius = _radius;
    self.clipsToBounds = YES;
    return self;
}

- (void)setShadowed:(BOOL)shadowed {
    _shadowed = shadowed;
    self.layer.shadowOpacity = shadowed ? 0.35 : 0;
    self.layer.shadowRadius = shadowed ? 16 : 0;
    self.layer.shadowOffset = CGSizeMake(0, 8);
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.masksToBounds = !shadowed;
}

- (CGFloat)currentRadius {
    return _radius;
}

- (void)setRadius:(CGFloat)radius {
    _radius = radius;
    self.layer.cornerRadius = radius;
    _clip.layer.cornerRadius = radius;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _clip.frame = self.bounds;
    _clip.layer.cornerRadius = _radius;
    _imageView.frame = _clip.bounds;
}

- (UIImage *)image {
    return _imageView.image;
}

- (void)setImage:(UIImage *)image {
    _imageView.image = image;
}

- (void)setImage:(UIImage *)image animated:(BOOL)animated {
    if (!animated) {
        _imageView.image = image;
        return;
    }
    [UIView transitionWithView:_imageView duration:SGRCrossfade options:UIViewAnimationOptionTransitionCrossDissolve
                    animations:^{ self->_imageView.image = image; } completion:nil];
}

@end

#pragma mark - art

@implementation SGGameArtView {
    UIImageView *_image;
    CALayer *_shadow;
    BOOL _shown;
    NSTimeInterval _settledAt;
    BOOL _tappable;
    BOOL _grounded;
}

- (instancetype)initWithName:(NSString *)name {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _image = [UIImageView new];
    _image.contentMode = UIViewContentModeScaleAspectFit;
    _image.tintColor = SGRPrimary();
    [self addSubview:_image];
    self.name = name;
    self.userInteractionEnabled = YES;
    return self;
}

- (instancetype)initWithFrame:(CGRect)frame {
    return [self initWithName:@"questionmark"];
}

- (void)setTappable:(BOOL)tappable {
    _tappable = tappable;
}

- (void)setGrounded:(BOOL)grounded {
    _grounded = grounded;
    [self setNeedsLayout];
}

- (void)setName:(NSString *)name {
    _name = [name copy];
    _image.image = [UIImage systemImageNamed:name];
    self.accessibilityLabel = name;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = MIN(self.bounds.size.width, self.bounds.size.height);
    _image.frame = CGRectMake((self.bounds.size.width - side) / 2, (self.bounds.size.height - side) / 2, side, side);
    if (_shadow) _shadow.frame = _image.frame;
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    _image.tintColor = SGRPrimary();
}

- (void)hideForEntrance {
    _shown = NO;
    self.alpha = 0;
    self.transform = CGAffineTransformMakeScale(0.7, 0.7);
}

- (NSTimeInterval)timeToSettle {
    return _settledAt;
}

- (void)popInAfter:(NSTimeInterval)delay {
    if (_shown) return;
    _shown = YES;
    _settledAt = delay + 0.35;
    if (SGRReduceMotion()) {
        self.alpha = 1;
        self.transform = CGAffineTransformIdentity;
        return;
    }
    self.transform = CGAffineTransformMakeScale(0.7, 0.7);
    [UIView animateWithDuration:0.35 delay:delay usingSpringWithDamping:0.7 initialSpringVelocity:0.4
                        options:UIViewAnimationOptionAllowUserInteraction animations:^{
        self.alpha = 1;
        self.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)fadeShadowIn:(NSTimeInterval)delay {
    _shadow.opacity = 0;
    [UIView animateWithDuration:0.4 delay:delay options:0 animations:^{ self->_shadow.opacity = 1; } completion:nil];
}

- (void)setName:(NSString *)name animated:(BOOL)animated {
    if (!animated) {
        [self setName:name];
        return;
    }
    [UIView transitionWithView:self duration:0.2 options:UIViewAnimationOptionTransitionCrossDissolve animations:^{
        [self setName:name];
    } completion:nil];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_tappable) [self squash];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_tappable && self.tapped) self.tapped();
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self squashQuietly];
}

- (void)squash {
    [UIView animateWithDuration:0.1 animations:^{ self.transform = CGAffineTransformMakeScale(0.9, 0.9); }];
}

- (void)squashQuietly {
    [UIView animateWithDuration:0.2 animations:^{ self.transform = CGAffineTransformIdentity; }];
}

@end

#pragma mark - number

@implementation SGGameNumber {
    UILabel *_label;
    NSInteger _value;
    NSTimer *_timer;
    NSInteger _from, _to;
    NSTimeInterval _start, _duration;
    void (^_done)(void);
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _label = [UILabel new];
    _label.textAlignment = NSTextAlignmentCenter;
    _label.adjustsFontSizeToFitWidth = YES;
    _label.minimumScaleFactor = 0.5;
    [self addSubview:_label];
    _value = NSIntegerMin;
    _font = SGRMonospacedDigitsFont(SGRFont(UIFontTextStyleTitle2, UIFontWeightSemibold, UIContentSizeCategoryExtraExtraLarge));
    _color = SGRPrimary();
    _alignment = NSTextAlignmentCenter;
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

- (void)willMoveToWindow:(UIWindow *)window {
    [super willMoveToWindow:window];
    if (!window) [_timer invalidate];
}

- (NSString *)accessibilityLabel {
    return _label.text;
}

- (void)setFont:(UIFont *)font {
    _font = font;
    _label.font = font;
}

- (void)setColor:(UIColor *)color {
    _color = color;
    _label.textColor = color;
}

- (void)setAlignment:(NSTextAlignment)alignment {
    _alignment = alignment;
    _label.textAlignment = alignment;
}

- (CGSize)sizeThatFits:(CGSize)size {
    return [_label sizeThatFits:size];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _label.frame = self.bounds;
}

- (void)setValue:(NSInteger)value animated:(BOOL)animated {
    [self setText:[NSString stringWithFormat:@"%ld", (long)value] animated:animated];
    _value = value;
}

- (void)setText:(NSString *)text animated:(BOOL)animated {
    if ([_label.text isEqualToString:text]) return;
    if (!animated || SGRReduceMotion()) {
        _label.text = text;
        return;
    }
    CATransition *fade = [CATransition animation];
    fade.type = kCATransitionFade;
    fade.duration = 0.2;
    [_label.layer addAnimation:fade forKey:@"text"];
    _label.text = text;
}

- (void)countTo:(NSInteger)value duration:(NSTimeInterval)duration done:(void (^)(void))done {
    [_timer invalidate];
    _from = _value == NSIntegerMin ? 0 : _value;
    _to = value;
    _start = CACurrentMediaTime();
    _duration = MAX(0.01, duration);
    _done = [done copy];
    if (SGRReduceMotion()) {
        [self setValue:value animated:NO];
        if (done) done();
        return;
    }
    _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30.0 target:self selector:@selector(countFrame:) userInfo:nil repeats:YES];
}

- (void)countFrame:(NSTimer *)timer {
    double t = MIN(1, (CACurrentMediaTime() - _start) / _duration);
    double eased = 1 - pow(1 - t, 3);
    NSInteger shown = (NSInteger)llround(_from + (_to - _from) * eased);
    [self setValue:shown animated:NO];
    if (t >= 1) [self finishCount];
}

- (void)finishCount {
    [_timer invalidate];
    _timer = nil;
    [self setValue:_to animated:NO];
    void (^done)(void) = _done;
    _done = nil;
    if (done) done();
}

- (NSString *)text {
    return _label.text;
}

@end

#pragma mark - lines

@implementation SGGameProgressLine {
    UIView *_fill;
    CGFloat _progress;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    self.layer.cornerRadius = 3;
    self.clipsToBounds = YES;
    _fill = [UIView new];
    _fill.backgroundColor = SGRAccent();
    [self addSubview:_fill];
    _fillColor = SGRAccent();
    return self;
}

- (void)setFillColor:(UIColor *)fillColor {
    _fillColor = fillColor;
    _fill.backgroundColor = fillColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat height = self.bounds.size.height;
    _fill.frame = CGRectMake(0, 0, self.bounds.size.width * _progress, height);
    _fill.layer.cornerRadius = height / 2;
}

- (void)setProgress:(CGFloat)progress animated:(BOOL)animated {
    _progress = MAX(0, MIN(1, progress));
    if (animated) {
        [UIView animateWithDuration:0.3 animations:^{ [self layoutSubviews]; }];
    } else {
        [self setNeedsLayout];
    }
}

- (CGFloat)progress {
    return _progress;
}

@end

@implementation SGGameTimerLine {
    UIView *_fill;
    NSTimer *_timer;
    NSTimeInterval _startedAt, _stoppedAt, _length;
    void (^_done)(void);
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    self.clipsToBounds = YES;
    _fill = [UIView new];
    _fill.backgroundColor = SGRAccent();
    [self addSubview:_fill];
    _fillColor = SGRAccent();
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

- (void)setFillColor:(UIColor *)fillColor {
    _fillColor = fillColor;
    _fill.backgroundColor = fillColor;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat used = _length > 0 ? MIN(1, MAX(0, self.elapsed / _length)) : 0;
    _fill.frame = CGRectMake(0, 0, self.bounds.size.width * (1 - used), self.bounds.size.height);
}

- (NSTimeInterval)elapsed {
    NSTimeInterval end = _stoppedAt > 0 ? _stoppedAt : CACurrentMediaTime();
    return _startedAt > 0 ? end - _startedAt : 0;
}

- (NSTimeInterval)remaining {
    return MAX(0, _length - self.elapsed);
}

- (void)runFor:(NSTimeInterval)seconds done:(void (^)(void))done {
    [_timer invalidate];
    _length = seconds;
    _startedAt = CACurrentMediaTime();
    _stoppedAt = 0;
    _done = [done copy];
    _timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30.0 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
}

- (void)tick:(NSTimer *)timer {
    [self setNeedsLayout];
    if (self.remaining <= 0) {
        [self stop];
        if (_done) {
            void (^done)(void) = _done;
            _done = nil;
            done();
        }
    }
}

- (void)stop {
    [_timer invalidate];
    _timer = nil;
    if (!_stoppedAt) _stoppedAt = CACurrentMediaTime();
}

- (void)reset {
    [_timer invalidate];
    _timer = nil;
    _startedAt = _stoppedAt = _length = 0;
    _done = nil;
    [self setNeedsLayout];
}

@end

#pragma mark - row

@implementation SGGameRow {
    UILabel *_titleLabel, *_detailLabel;
}

+ (CGFloat)height {
    return 56;
}

- (instancetype)initWithArt:(NSString *)art {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _art = [[SGGameArtView alloc] initWithName:art];
    [self addSubview:_art];
    _titleLabel = [UILabel new];
    _titleLabel.font = SGRFont(UIFontTextStyleBody, UIFontWeightMedium, UIContentSizeCategoryExtraExtraLarge);
    _titleLabel.textColor = SGRPrimary();
    [self addSubview:_titleLabel];
    _detailLabel = [UILabel new];
    _detailLabel.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraExtraLarge);
    _detailLabel.textColor = SGRSecondary();
    [self addSubview:_detailLabel];
    _value = [[SGGameNumber alloc] initWithFrame:CGRectZero];
    _value.font = SGRMonospacedDigitsFont(SGRFont(UIFontTextStyleBody, UIFontWeightSemibold, UIContentSizeCategoryExtraExtraLarge));
    _value.alignment = NSTextAlignmentRight;
    [self addSubview:_value];
    _cover = [[SGGameCoverView alloc] initWithFrame:CGRectZero];
    _cover.radius = 6;
    [self addSubview:_cover];
    return self;
}

- (void)showCover:(SGGameCoverView *)cover {
    _cover.image = cover.image;
    [_cover setHidden:cover.image == nil];
    [_art setHidden:cover.image != nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat h = self.bounds.size.height, side = 32, y = (h - side) / 2;
    _art.frame = CGRectMake(0, y, side, side);
    _cover.frame = CGRectMake(0, y, side, side);
    CGFloat valueWidth = MIN(80, self.bounds.size.width / 3);
    _value.frame = CGRectMake(self.bounds.size.width - valueWidth, 0, valueWidth, h);
    CGFloat lead = side + 12;
    _titleLabel.frame = CGRectMake(lead, 8, self.bounds.size.width - lead - valueWidth - 8, 22);
    _detailLabel.frame = CGRectMake(lead, 30, self.bounds.size.width - lead - valueWidth - 8, 18);
}

@end

#pragma mark - answers

@implementation SGGameAnswerRow {
    UILabel *_title, *_detail;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.layer.cornerRadius = 14;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _title = [UILabel new];
    _title.font = SGRFont(UIFontTextStyleBody, UIFontWeightMedium, UIContentSizeCategoryExtraExtraLarge);
    _title.textColor = SGRPrimary();
    [self addSubview:_title];
    _detail = [UILabel new];
    _detail.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightRegular, UIContentSizeCategoryExtraExtraLarge);
    _detail.textColor = SGRSecondary();
    [self addSubview:_detail];
    _answerState = SGGameAnswerStateIdle;
    return self;
}

- (NSString *)accessibilityLabel {
    return _detail.text.length ? [NSString stringWithFormat:@"%@, %@", _title.text, _detail.text] : _title.text;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat pad = 16;
    if (_detail.text.length) {
        _title.frame = CGRectMake(pad, 8, self.bounds.size.width - pad * 2, 22);
        _detail.frame = CGRectMake(pad, 30, self.bounds.size.width - pad * 2, 18);
    } else {
        _title.frame = CGRectMake(pad, 0, self.bounds.size.width - pad * 2, self.bounds.size.height);
    }
}

- (void)paint {
    [self layoutSubviews];
    UIColor *fill = [UIColor colorWithWhite:1 alpha:0.08];
    if (_answerState == SGGameAnswerStateRight) fill = [SGRAccent() colorWithAlphaComponent:0.30];
    else if (_answerState == SGGameAnswerStateWrong) fill = [[UIColor redColor] colorWithAlphaComponent:0.28];
    else if (_answerState == SGGameAnswerStateDimmed) fill = [UIColor colorWithWhite:1 alpha:0.03];
    self.backgroundColor = fill;
    self.alpha = _answerState == SGGameAnswerStateDimmed ? 0.55 : 1;
}

- (void)setAnswerState:(SGGameAnswerState)state animated:(BOOL)animated {
    _answerState = state;
    if (animated) [UIView animateWithDuration:0.2 animations:^{ [self paint]; }];
    else [self paint];
}

- (void)setTitle:(NSString *)title {
    _title = [title copy];
    _title.text = title;
}

- (NSString *)title {
    return _title.text;
}

- (void)setDetail:(NSString *)detail {
    _detail.text = detail;
    [self setNeedsLayout];
}

- (NSString *)detail {
    return _detail.text;
}

@end

@implementation SGGameAnswerList {
    NSMutableArray<SGGameAnswerRow *> * _rows;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _rows = [NSMutableArray array];
    _rowHeight = 52;
    _spacing = 8;
    _enabled = YES;
    return self;
}

- (CGFloat)heightForCount:(NSInteger)count {
    return count > 0 ? count * _rowHeight + (count - 1) * _spacing : 0;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat y = 0;
    for (SGGameAnswerRow *row in _rows) {
        row.frame = CGRectMake(0, y, self.bounds.size.width, _rowHeight);
        y += _rowHeight + _spacing;
    }
}

- (void)rowsFor:(NSInteger)count {
    while (_rows.count < (NSUInteger)count) {
        SGGameAnswerRow *row = [[SGGameAnswerRow alloc] initWithFrame:CGRectZero];
        [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_rows addObject:row];
        [self addSubview:row];
    }
    for (NSInteger i = 0; i < (NSInteger)_rows.count; i++) _rows[i].hidden = i >= count;
}

- (void)rowTapped:(SGGameAnswerRow *)row {
    if (!_enabled) return;
    NSInteger index = [_rows indexOfObject:row];
    if (index == NSNotFound || !_picked) return;
    _picked(index);
}

- (void)fillTitles:(NSArray<NSString *> *)titles details:(NSArray<NSString *> *)details animated:(BOOL)animated {
    [self rowsFor:titles.count];
    for (NSInteger i = 0; i < (NSInteger)titles.count; i++) {
        SGGameAnswerRow *row = _rows[i];
        row.title = titles[i];
        row.detail = i < (NSInteger)details.count ? details[i] : nil;
        [row setAnswerState:SGGameAnswerStateIdle animated:NO];
    }
    [self setNeedsLayout];
    if (animated) {
        for (SGGameAnswerRow *row in _rows) if (!row.hidden) {
            row.alpha = 0;
            [UIView animateWithDuration:0.25 animations:^{ row.alpha = 1; }];
        }
    }
}

- (void)showSongs:(NSArray<SGGameSong *> *)songs animated:(BOOL)animated {
    NSMutableArray *titles = [NSMutableArray array], *details = [NSMutableArray array];
    for (SGGameSong *song in songs) {
        [titles addObject:song.title ?: @""];
        [details addObject:song.artistLine ?: @""];
    }
    [self fillTitles:titles details:details animated:animated];
}

- (void)showWords:(NSArray<NSString *> *)words animated:(BOOL)animated {
    [self fillTitles:words details:@[] animated:animated];
}

- (void)setState:(SGGameAnswerState)state at:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_rows.count) return;
    [_rows[index] setAnswerState:state animated:YES];
}

- (SGGameAnswerState)stateAt:(NSInteger)index {
    return index >= 0 && index < (NSInteger)_rows.count ? _rows[index].answerState : SGGameAnswerStateIdle;
}

- (void)resetStates {
    for (SGGameAnswerRow *row in _rows) [row setAnswerState:SGGameAnswerStateIdle animated:NO];
}

- (void)setEnabled:(BOOL)enabled {
    _enabled = enabled;
    self.userInteractionEnabled = enabled;
}

- (SGGameAnswerRow *)rowAt:(NSInteger)index {
    return index >= 0 && index < (NSInteger)_rows.count ? _rows[index] : nil;
}

@end

#pragma mark - audio watch

@interface SGGameAudioWatch () <SGPlayerStateObserver>
@end

@implementation SGGameAudioWatch

- (instancetype)init {
    if (!(self = [super init])) return nil;
    SGAddPlayerStateObserver(self);
    return self;
}

- (SGGameMusicSnapshot *)snapshot {
    SPTPlayerState *state = SGPlayerState();
    if (!state) return nil;
    SGGameMusicSnapshot *snapshot = [SGGameMusicSnapshot new];
    snapshot.track = SGURIString(state.track.URI);
    snapshot.context = SGURIString(state.contextURI);
    snapshot.position = state.position;
    snapshot.playing = state.isPlaying;
    snapshot.shuffling = state.options.shufflingContext;
    snapshot.repeatingContext = state.options.repeatingContext;
    snapshot.repeatingTrack = state.options.repeatingTrack;
    snapshot.hasOptions = state.options != nil;
    return snapshot;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (self.changed) self.changed([self snapshot]);
}

@end
