#import "SGPinnedPreview.h"

static void *kPinnedContext = &kPinnedContext;
static const CGFloat kFadeHeight = 24, kSide = 8;

@implementation SGPinnedPreview {
    UITableView *_table;
    UIView *_band;
    UIView *_clip;
    CAGradientLayer *_fade;
    BOOL _observing, _insetting;
    double _height, _reported;
}

- (instancetype)initWithTable:(UITableView *)table card:(UIView *)card full:(double)full compact:(double)compact {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _table = table;
    _card = card;
    _full = full;
    _compact = compact;
    _height = compact;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = NO;

    _clip = [UIView new];
    _clip.clipsToBounds = YES;
    [self addSubview:_clip];
    _band = [UIView new];
    _band.backgroundColor = UIColor.clearColor;
    [_clip addSubview:_band];
    [_clip addSubview:card];

    _fade = [CAGradientLayer layer];
    _fade.colors = @[(id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    _fade.locations = @[@0, @1];
    _clip.layer.mask = _fade;
    self.alpha = 0;
    return self;
}

- (void)dealloc { [self stopObserving]; }

- (void)pin {
    if (!_observing) {
        for (NSString *key in @[@"contentOffset", @"contentSize", @"contentInset"]) {
            [_table addObserver:self forKeyPath:key options:NSKeyValueObservingOptionNew context:kPinnedContext];
        }
        _observing = YES;
        _table.showsVerticalScrollIndicator = YES;
    }
    [self relayout];
}

- (void)stopObserving {
    if (!_observing) return;
    for (NSString *key in @[@"contentOffset", @"contentSize", @"contentInset"]) {
        [_table removeObserver:self forKeyPath:key context:kPinnedContext];
    }
    _observing = NO;
}

- (void)unpin {
    [self stopObserving];
    [UIView animateWithDuration:0.2 animations:^{ self.alpha = 0; }];
}

- (void)willMoveToSuperview:(UIView *)superview {
    [super willMoveToSuperview:superview];
    if (!superview) [self stopObserving];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    if (context != kPinnedContext) return [super observeValueForKeyPath:keyPath ofObject:object change:change context:context];
    [self relayout];
}

// The card keeps the table's width less its side margins and sits just under the table's top inset;
// the fade is only as tall as the room left under it.
- (void)relayout {
    if (!self.superview) return;
    CGRect area = self.bounds;
    CGFloat width = area.size.width;
    _clip.frame = area;
    _fade.frame = area;
    _card.frame = CGRectMake(kSide, 0, MAX(0, width - 2 * kSide), [self shownHeight]);
    _card.layer.cornerRadius = _radius;
    _card.clipsToBounds = YES;
    _band.frame = _card.frame;
    CGSize size = CGSizeMake(width, [self shownHeight] + kFadeHeight);
    if (!CGSizeEqualToSize(self.frame.size, size)) {
        self.frame = CGRectMake(self.frame.origin.x, self.frame.origin.y, size.width, size.height);
    }
    _fade.locations = @[@(MAX(0, [self shownHeight] / MAX(size.height, 1))), @1];
    _reported = [self shownHeight];
    self.alpha = _covered ? 0 : 1;
}

// How tall the card would like to be: the table's visible top room, held between compact and full.
- (CGFloat)fittedHeight {
    CGFloat top = _table.adjustedContentInset.top + _table.contentOffset.y;
    (void)top;
    return MAX(_compact, MIN(_full, _height));
}

- (void)takeHeight:(double)height {
    _height = height;
    [self relayout];
}

- (double)shownHeight {
    if (_covered) return _compact;
    return MAX(_compact, MIN(_full, _height));
}

- (void)setFocus:(double)focus {
    _focus = focus;
    _height = _full * MAX(0, MIN(1, focus));
    [self relayout];
}

- (void)setRadius:(double)radius {
    _radius = radius;
    _card.layer.cornerRadius = radius;
}

- (void)setCovered:(BOOL)covered {
    if (_covered == covered) return;
    _covered = covered;
    [UIView animateWithDuration:0.2 animations:^{ self.alpha = covered ? 0 : 1; }];
    [self relayout];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self relayout];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self pin];
}

@end
