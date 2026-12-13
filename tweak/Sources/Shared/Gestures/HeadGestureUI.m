// The head gestures page's views: the preview at the top, the training ring, the try sheet and the
// training sheet. They read the settings and the watcher (HeadGestures.x) and never touch motion
// themselves.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import <AudioToolbox/AudioToolbox.h>
#import "HeadGestures.h"

#pragma mark - the ring

@implementation SGHeadRing {
    NSArray<UIView *> *_ticks;
    UIView *_dot;
    UIImageView *_check;
    BOOL _done;
    CGPoint _offset;
    CGFloat _fill, _lit, _strength;
    UIColor *_color;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    NSMutableArray<UIView *> *ticks = [NSMutableArray array];
    for (NSInteger i = 0; i < 32; i++) {
        UIView *tick = [UIView new];
        tick.backgroundColor = UIColor.whiteColor;
        tick.layer.cornerRadius = 1;
        [self addSubview:tick];
        [ticks addObject:tick];
    }
    _ticks = ticks;
    _dot = [UIView new];
    _dot.backgroundColor = UIColor.whiteColor;
    _dot.layer.cornerRadius = 7;
    [self addSubview:_dot];
    _check = SGSymbolView(@"checkmark", 34, UIImageSymbolWeightBold, 40);
    _check.tintColor = SGGreen();
    _check.hidden = YES;
    _check.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
    [self addSubview:_check];
    _color = UIColor.whiteColor;
    return self;
}

- (CGSize)intrinsicContentSize { return CGSizeMake(160, 160); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    CGFloat outer = MIN(self.bounds.size.width, self.bounds.size.height) / 2 - 4;
    CGFloat inner = outer - 14;
    [_ticks enumerateObjectsUsingBlock:^(UIView *tick, NSUInteger index, BOOL *stop) {
        CGFloat angle = -M_PI_2 + 2 * M_PI * (CGFloat)index / (CGFloat)self->_ticks.count;
        CGFloat radius = index % 8 == 0 ? outer : inner;
        tick.bounds = CGRectMake(0, 0, index % 8 == 0 ? 3 : 2, index % 8 == 0 ? 12 : 8);
        tick.center = CGPointMake(center.x + cos(angle) * radius, center.y + sin(angle) * radius);
        tick.transform = CGAffineTransformMakeRotation(angle + M_PI_2);
    }];
    _check.center = center;
    [self placeDot];
}

- (void)placeDot {
    CGPoint center = CGPointMake(CGRectGetMidX(self.bounds), CGRectGetMidY(self.bounds));
    CGFloat radius = MIN(self.bounds.size.width, self.bounds.size.height) / 2 - 4;
    CGFloat angle = -M_PI_2 + 2 * M_PI * _fill;
    _dot.center = CGPointMake(center.x + cos(angle) * radius + _offset.x, center.y + sin(angle) * radius + _offset.y);
}

- (void)drawFill:(double)fill lit:(double)lit strength:(double)strength color:(UIColor *)color {
    _fill = MAX(0, MIN(1, fill));
    _lit = MAX(0, MIN(1, lit));
    _strength = MAX(0, MIN(1, strength));
    _color = color ?: UIColor.whiteColor;
    NSUInteger count = _ticks.count;
    [_ticks enumerateObjectsUsingBlock:^(UIView *tick, NSUInteger index, BOOL *stop) {
        CGFloat share = (CGFloat)index / (CGFloat)count;
        BOOL on = share <= self->_lit;
        tick.backgroundColor = on ? self->_color : [UIColor colorWithWhite:1 alpha:0.2];
        tick.alpha = on ? 0.4 + 0.6 * self->_strength : 0.4;
    }];
    _dot.backgroundColor = _color;
    _dot.alpha = 0.5 + 0.5 * _strength;
    [self setNeedsLayout];
}

- (void)setOffset:(CGPoint)offset { _offset = offset; [self setNeedsLayout]; }
- (CGPoint)offset { return _offset; }

- (void)setDone:(BOOL)done {
    _done = done;
    _check.hidden = !done;
    _dot.hidden = done;
    if (done) _check.tintColor = SGGreen();
}

- (BOOL)done { return _done; }

@end

#pragma mark - one line of the try sheet

@implementation SGHeadTryLine {
    UILabel *_title, *_note;
    UIImageView *_mark;
}

- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    self.layer.cornerRadius = 12;
    self.layer.cornerCurve = kCACornerCurveContinuous;

    _mark = SGSymbolView(symbol, 15, UIImageSymbolWeightSemibold, 24);
    _mark.tintColor = SGGrey();
    [self addSubview:_mark];

    _title = [UILabel new];
    _title.text = title;
    _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _title.textColor = UIColor.whiteColor;
    [self addSubview:_title];

    _note = [UILabel new];
    _note.font = SGSubtitleFont();
    _note.textColor = SGGrey();
    [self addSubview:_note];

    _mark.translatesAutoresizingMaskIntoConstraints = NO;
    _title.translatesAutoresizingMaskIntoConstraints = NO;
    _note.translatesAutoresizingMaskIntoConstraints = NO;
    [NSLayoutConstraint activateConstraints:@[
        [_mark.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12],
        [_mark.centerYAnchor constraintEqualToAnchor:self.centerYAnchor],
        [_mark.widthAnchor constraintEqualToConstant:24],
        [_mark.heightAnchor constraintEqualToConstant:24],
        [_title.leadingAnchor constraintEqualToAnchor:_mark.trailingAnchor constant:10],
        [_title.topAnchor constraintEqualToAnchor:self.topAnchor constant:10],
        [_title.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-12],
        [_note.leadingAnchor constraintEqualToAnchor:_title.leadingAnchor],
        [_note.topAnchor constraintEqualToAnchor:_title.bottomAnchor constant:1],
        [_note.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-10],
    ]];
    return self;
}

- (void)counted:(NSString *)note {
    _mark.image = [UIImage systemImageNamed:@"checkmark.circle.fill"];
    _mark.tintColor = SGGreen();
    _note.text = note;
    _title.textColor = UIColor.whiteColor;
}

- (void)missed:(NSString *)note {
    _mark.image = [UIImage systemImageNamed:@"xmark.circle.fill"];
    _mark.tintColor = SGRed();
    _note.text = note;
}

@end

#pragma mark - the try sheet

@implementation SGHeadTrySheet {
    UILabel *_status;
    UIView *_pad, *_dot;
    SGHeadTryLine *_nod, *_shake;
    CADisplayLink *_link;
    CFTimeInterval _last;
    CGFloat _phase, _kick;
    BOOL _seenNod, _seenShake;
    id _observer;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Try a nod and a shake";
    self.view.backgroundColor = SGPageBackground();

    _status = [UILabel new];
    _status.font = [UIFont systemFontOfSize:15];
    _status.textColor = SGGrey();
    _status.numberOfLines = 0;
    _status.textAlignment = NSTextAlignmentCenter;
    _status.text = SGHeadGesturesAvailable() ? @"Your headphones are sending head movement. Nod twice, then shake your head." : SGHeadGesturesStatus();

    _pad = [UIView new];
    _pad.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    _pad.layer.cornerRadius = 24;
    _pad.layer.cornerCurve = kCACornerCurveContinuous;
    _pad.clipsToBounds = YES;
    _dot = [UIView new];
    _dot.backgroundColor = SGGreen();
    _dot.layer.cornerRadius = 9;
    [_pad addSubview:_dot];

    _nod = [[SGHeadTryLine alloc] initWithTitle:@"Nod twice" symbol:@"arrow.down"];
    _shake = [[SGHeadTryLine alloc] initWithTitle:@"Shake your head" symbol:@"arrow.left.and.right"];

    UILabel *note = [UILabel new];
    note.font = SGSubtitleFont();
    note.textColor = SGGrey();
    note.textAlignment = NSTextAlignmentCenter;
    note.numberOfLines = 0;
    note.text = @"Nothing is liked or skipped while you try.";

    for (UIView *view in @[_status, _pad, _nod, _shake, note]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:view];
    }
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_status.topAnchor constraintEqualToAnchor:safe.topAnchor constant:16],
        [_status.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [_status.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [_pad.topAnchor constraintEqualToAnchor:_status.bottomAnchor constant:16],
        [_pad.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_pad.widthAnchor constraintEqualToAnchor:self.view.widthAnchor multiplier:0.6],
        [_pad.heightAnchor constraintEqualToAnchor:_pad.widthAnchor],
        [_nod.topAnchor constraintEqualToAnchor:_pad.bottomAnchor constant:16],
        [_nod.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [_nod.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [_shake.topAnchor constraintEqualToAnchor:_nod.bottomAnchor constant:8],
        [_shake.leadingAnchor constraintEqualToAnchor:_nod.leadingAnchor],
        [_shake.trailingAnchor constraintEqualToAnchor:_nod.trailingAnchor],
        [note.topAnchor constraintEqualToAnchor:_shake.bottomAnchor constant:14],
        [note.leadingAnchor constraintEqualToAnchor:_nod.leadingAnchor],
        [note.trailingAnchor constraintEqualToAnchor:_nod.trailingAnchor],
    ]];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    SGHeadGesturesSetTrial(YES);
    __weak typeof(self) weakSelf = self;
    _observer = [NSNotificationCenter.defaultCenter addObserverForName:SGHeadGestureDidHappenNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        [weakSelf happened:(SGHeadGestureKind)[note.userInfo[@"kind"] integerValue]];
    }];
    _last = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    SGHeadGesturesSetTrial(NO);
    [_link invalidate];
    _link = nil;
    if (_observer) [NSNotificationCenter.defaultCenter removeObserver:_observer];
    _observer = nil;
}

- (void)happened:(SGHeadGestureKind)kind {
    _kick = 1;
    if (kind == SGHeadGestureKindNod) {
        _seenNod = YES;
        [_nod counted:@"Seen"];
    } else {
        _seenShake = YES;
        [_shake counted:@"Seen"];
    }
    [self seen:_seenNod && _seenShake hint:nil];
    [[UIImpactFeedbackGenerator new] impactOccurred];
}

- (void)seen:(BOOL)seen hint:(NSString *)hint {
    if (!SGHeadGesturesAvailable()) {
        _status.text = SGHeadGesturesStatus();
        return;
    }
    NSMutableString *text = [NSMutableString string];
    if (seen) [text appendString:@"Works. It would: "];
    else if (_seenNod || _seenShake) [text appendString:@"Almost. "];
    else [text appendString:@"Your headphones are sending head movement. Nod twice, then shake your head."];
    if (_seenNod && _seenShake) [text setString:@"Works. Both gestures were seen."];
    if (hint.length) [text appendFormat:@" %@", hint];
    _status.text = text;
}

- (void)tick {
    CFTimeInterval now = CACurrentMediaTime();
    CGFloat step = _last ? (CGFloat)(now - _last) : 0;
    _last = now;
    _phase += step * 1.2f;
    _kick = MAX(0, _kick - step * 3);
    CGFloat radius = MIN(_pad.bounds.size.width, _pad.bounds.size.height) * 0.28f;
    CGPoint center = CGPointMake(CGRectGetMidX(_pad.bounds), CGRectGetMidY(_pad.bounds));
    _dot.center = CGPointMake(center.x + cos(_phase) * radius * (0.4f + 0.6f * _kick),
                             center.y + sin(_phase * 1.7f) * radius * (0.4f + 0.6f * _kick));
}

- (void)finish {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - the train sheet

static NSString *const kTrainNodHint = @"Like saying yes. After the tone, nod again.";
static NSString *const kTrainShakeHint = @"Left, right, left. After the tone, shake again.";
static NSString *const kTrainMoveHint = @"Look around and nod along to music. Walk, if you'll use the gestures while walking.";

@implementation SGHeadTrainSheet {
    SGHeadRing *_ring;
    UILabel *_counter, *_title, *_subtitle;
    UIButton *_redo, *_action;
    CADisplayLink *_link;
    UIImpactFeedbackGenerator *_impact;
    UINotificationFeedbackGenerator *_notify;
    NSInteger _phase, _count;
    BOOL _moving, _learnedAny, _learning;
    NSString *_hint, *_doneTitle, *_doneText;
    double _fill, _last, _missedAt;
    id _observer;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Teach your gestures";
    self.view.backgroundColor = SGPageBackground();
    _impact = [UIImpactFeedbackGenerator new];
    _notify = [UINotificationFeedbackGenerator new];

    _ring = [[SGHeadRing alloc] initWithFrame:CGRectZero];
    _counter = [UILabel new];
    _counter.font = [UIFont monospacedDigitSystemFontOfSize:15 weight:UIFontWeightMedium];
    _counter.textColor = SGGrey();
    _counter.textAlignment = NSTextAlignmentCenter;
    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    _title.textColor = UIColor.whiteColor;
    _title.textAlignment = NSTextAlignmentCenter;
    _subtitle = [UILabel new];
    _subtitle.font = SGSubtitleFont();
    _subtitle.textColor = SGGrey();
    _subtitle.numberOfLines = 0;
    _subtitle.textAlignment = NSTextAlignmentCenter;

    _redo = [UIButton buttonWithType:UIButtonTypeSystem];
    [_redo setTitle:@"Redo last" forState:UIControlStateNormal];
    [_redo addTarget:self action:@selector(redo) forControlEvents:UIControlEventTouchUpInside];
    _action = [UIButton buttonWithType:UIButtonTypeSystem];
    [_action setTitle:@"Next" forState:UIControlStateNormal];
    _action.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _action.backgroundColor = SGGreen();
    [_action setTitleColor:UIColor.blackColor forState:UIControlStateNormal];
    _action.layer.cornerRadius = 14;
    _action.layer.cornerCurve = kCACornerCurveContinuous;
    [_action addTarget:self action:@selector(act) forControlEvents:UIControlEventTouchUpInside];

    for (UIView *view in @[_ring, _counter, _title, _subtitle, _redo, _action]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [self.view addSubview:view];
    }
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_ring.topAnchor constraintEqualToAnchor:safe.topAnchor constant:20],
        [_ring.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_ring.widthAnchor constraintEqualToConstant:160],
        [_ring.heightAnchor constraintEqualToConstant:160],
        [_counter.topAnchor constraintEqualToAnchor:_ring.bottomAnchor constant:10],
        [_counter.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_title.topAnchor constraintEqualToAnchor:_counter.bottomAnchor constant:16],
        [_title.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:24],
        [_title.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-24],
        [_subtitle.topAnchor constraintEqualToAnchor:_title.bottomAnchor constant:6],
        [_subtitle.leadingAnchor constraintEqualToAnchor:_title.leadingAnchor],
        [_subtitle.trailingAnchor constraintEqualToAnchor:_title.trailingAnchor],
        [_action.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [_action.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
        [_action.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
        [_action.heightAnchor constraintEqualToConstant:50],
        [_redo.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
        [_redo.bottomAnchor constraintEqualToAnchor:_action.topAnchor constant:-8],
    ]];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    __weak typeof(self) weakSelf = self;
    _observer = [NSNotificationCenter.defaultCenter addObserverForName:SGHeadLearningProgressNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        [weakSelf counted:(SGHeadGestureKind)[note.userInfo[@"kind"] integerValue] count:[note.userInfo[@"count"] integerValue]];
    }];
    _last = 0;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    [self begin:0];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (_learning) { _learning = NO; SGHeadGesturesEndLearning(); }
    [_link invalidate];
    _link = nil;
    if (_observer) [NSNotificationCenter.defaultCenter removeObserver:_observer];
    _observer = nil;
}

- (void)begin:(NSInteger)phase {
    _phase = MAX(0, MIN(3, phase));
    _count = 0;
    _moving = _phase == 2;
    _fill = 0;
    _missedAt = CACurrentMediaTime();
    if (_phase == 0) {
        _hint = kTrainNodHint;
        _learning = YES;
        SGHeadGesturesBeginLearning();
    } else if (_phase == 1) {
        _hint = kTrainShakeHint;
    } else if (_phase == 2) {
        _hint = kTrainMoveHint;
    } else {
        _hint = nil;
    }
    [_notify prepare];
    [_impact prepare];
    [self show];
}

- (void)show {
    if (_phase == 0) {
        _title.text = @"Nod five times";
        _subtitle.text = @"Five nods, five shakes and 20 seconds of moving as usual. Learned gestures follow how you nod and shake, and are checked against the rest of your movement.";
    } else if (_phase == 1) {
        _title.text = @"Shake five times";
        _subtitle.text = _hint;
    } else if (_phase == 2) {
        _title.text = @"Move as you usually do";
        _subtitle.text = _hint;
    } else {
        _title.text = _doneTitle ?: @"Your gestures are set";
        _subtitle.text = _doneText ?: @"";
    }
    _action.hidden = _phase == 3;
    _redo.hidden = _phase == 3;
    _ring.hidden = _phase == 3;
    _counter.hidden = _phase == 3;
    [_action setTitle:_phase == 2 ? @"Done" : @"Next" forState:UIControlStateNormal];
    [self showText];
}

- (void)showText {
    _counter.text = _phase < 2 ? [NSString stringWithFormat:@"%ld of %d", (long)_count, 5]
                              : _phase == 2 ? [NSString stringWithFormat:@"%.0f s", _fill * 20] : nil;
    double lit = _phase < 2 ? _count / 5.0 : _fill;
    [_ring drawFill:lit lit:lit strength:0.9 color:SGGreen()];
}

- (void)counted:(SGHeadGestureKind)kind count:(NSInteger)count {
    BOOL wants = (_phase == 0 && kind == SGHeadGestureKindNod) || (_phase == 1 && kind == SGHeadGestureKindShake);
    if (!wants || _moving) return;
    _count = MIN(5, count);
    [_impact impactOccurred];
    if (_count >= 5) {
        [_notify notificationOccurred:UINotificationFeedbackTypeSuccess];
        [self next];
        return;
    }
    [self showText];
}

- (void)next {
    if (_phase == 3) return;
    if (_phase == 2) {
        [self learn];
        return;
    }
    [self begin:_phase + 1];
}

- (void)redo {
    if (_phase == 3) return;
    [self begin:_phase];
}

- (void)learn {
    _learning = NO;
    NSDictionary *learned = SGHeadGesturesEndLearning();
    _learnedAny = learned.count > 0;
    if (learned[@"nod"] && learned[@"shake"]) {
        _doneTitle = @"Your gestures are set";
        _doneText = @"Your nods and shakes were learned from this try.";
    } else if (learned[@"nod"]) {
        _doneTitle = @"Your nods are set";
        _doneText = @"Shakes stay as they were: no shake was seen.";
    } else if (learned[@"shake"]) {
        _doneTitle = @"Your shakes are set";
        _doneText = @"Nods stay as they were: no nod was seen.";
    } else {
        _doneTitle = @"Nothing learned";
        _doneText = @"No nod or shake was seen. Try them a little quicker and bigger.";
    }
    [self learned:learned];
    _phase = 3;
    [_notify notificationOccurred:_learnedAny ? UINotificationFeedbackTypeSuccess : UINotificationFeedbackTypeWarning];
    [self show];
}

- (void)learned:(NSDictionary *)learned {
    if (learned.count) SGLog(@"head gestures: learned %@", learned);
}

- (void)seen:(NSString *)seen {
    _subtitle.text = seen;
}

- (void)stepDone {
    [self next];
}

- (void)act {
    if (_phase == 3) {
        [self finish];
        return;
    }
    [self next];
}

- (void)finish {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)tick {
    CFTimeInterval now = CACurrentMediaTime();
    CGFloat step = _last ? (CGFloat)(now - _last) : 0;
    _last = now;
    if (_phase != 2) return;
    _fill = MIN(1, _fill + step / 20.0);
    if (_fill >= 1) {
        [self learn];
        return;
    }
    [self showText];
}

@end

#pragma mark - the preview

@implementation SGHeadGesturesPreview {
    NSArray<UIView *> *_heads;
    NSArray<UILabel *> *_actions;
    BOOL _paused;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    NSMutableArray<UIView *> *heads = [NSMutableArray array];
    NSMutableArray<UILabel *> *actions = [NSMutableArray array];
    for (NSString *symbol in @[@"arrow.down", @"arrow.left.and.right"]) {
        UIView *head = [UIView new];
        head.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        head.layer.cornerRadius = 28;
        head.layer.cornerCurve = kCACornerCurveContinuous;
        UIImageView *glyph = SGSymbolView(symbol, 22, UIImageSymbolWeightSemibold, 28);
        glyph.tintColor = UIColor.whiteColor;
        glyph.translatesAutoresizingMaskIntoConstraints = NO;
        [head addSubview:glyph];
        [NSLayoutConstraint activateConstraints:@[
            [glyph.centerXAnchor constraintEqualToAnchor:head.centerXAnchor],
            [glyph.centerYAnchor constraintEqualToAnchor:head.centerYAnchor],
        ]];
        [self addSubview:head];
        [heads addObject:head];
        UILabel *label = [UILabel new];
        label.font = SGSubtitleFont();
        label.textColor = SGGrey();
        label.textAlignment = NSTextAlignmentCenter;
        [self addSubview:label];
        [actions addObject:label];
    }
    _heads = heads;
    _actions = actions;
    [self refresh];
    return self;
}

- (void)refresh {
    _actions[0].text = [NSString stringWithFormat:@"Double nod: %@", SGHeadActionNames()[(NSUInteger)SGHeadGestureAction(SGHeadGestureKindNod)]];
    _actions[1].text = [NSString stringWithFormat:@"Shake: %@", SGHeadActionNames()[(NSUInteger)SGHeadGestureAction(SGHeadGestureKindShake)]];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat half = self.bounds.size.width / 2;
    [_heads enumerateObjectsUsingBlock:^(UIView *head, NSUInteger index, BOOL *stop) {
        head.frame = CGRectMake(half * index + half / 2 - 28, 8, 56, 56);
        self->_actions[index].frame = CGRectMake(half * index, 70, half, 18);
    }];
}

- (void)animate:(BOOL)animate {
    if (_paused) animate = NO;
    for (NSUInteger index = 0; index < _heads.count; index++) {
        UIView *head = _heads[index];
        [head.layer removeAllAnimations];
        if (!animate) continue;
        BOOL nod = index == 0;
        [UIView animateKeyframesWithDuration:2.1 delay:index * 0.5 options:UIViewKeyframeAnimationOptionRepeat | UIViewKeyframeAnimationOptionAutoreverse animations:^{
            if (nod) {
                [UIView addKeyframeWithRelativeStartTime:0 relativeDuration:0.2 animations:^{ head.transform = CGAffineTransformMakeTranslation(0, 14); }];
                [UIView addKeyframeWithRelativeStartTime:0.2 relativeDuration:0.2 animations:^{ head.transform = CGAffineTransformIdentity; }];
                [UIView addKeyframeWithRelativeStartTime:0.4 relativeDuration:0.2 animations:^{ head.transform = CGAffineTransformMakeTranslation(0, 14); }];
                [UIView addKeyframeWithRelativeStartTime:0.6 relativeDuration:0.2 animations:^{ head.transform = CGAffineTransformIdentity; }];
            } else {
                [UIView addKeyframeWithRelativeStartTime:0 relativeDuration:0.15 animations:^{ head.transform = CGAffineTransformMakeTranslation(-12, 0); }];
                [UIView addKeyframeWithRelativeStartTime:0.15 relativeDuration:0.2 animations:^{ head.transform = CGAffineTransformMakeTranslation(12, 0); }];
                [UIView addKeyframeWithRelativeStartTime:0.35 relativeDuration:0.2 animations:^{ head.transform = CGAffineTransformMakeTranslation(-12, 0); }];
                [UIView addKeyframeWithRelativeStartTime:0.55 relativeDuration:0.15 animations:^{ head.transform = CGAffineTransformIdentity; }];
            }
        } completion:nil];
    }
}

- (void)setPinnedPaused:(BOOL)paused {
    _paused = paused;
    [self animate:!paused];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self animate:self.window != nil];
}

@end
