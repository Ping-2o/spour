#import "SGPreview.h"
#import "SGPageStyle.h"

// Chroma lays the preview out against a 402pt phone and scales it to whatever width it is given.
static const CGFloat kPreviewWidth = 402;

static NSDictionary *valuesForKeys(NSArray<NSString *> *keys) {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSString *key in keys) {
        id value = [NSUserDefaults.standardUserDefaults objectForKey:key];
        if (value) values[key] = value;
    }
    return values;
}

@implementation SGRSettingsPreview {
    CGFloat _cardHeight, _screenHeight;
    NSArray<NSString *> *_keys;
    NSDictionary *_values;
    void (^_changed)(NSString *key);
    BOOL _shown;
    UIView *_ring;
    NSUInteger _ringTurn;
}

- (instancetype)initWithCardHeight:(CGFloat)cardHeight screenHeight:(CGFloat)screenHeight background:(UIColor *)background {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _cardHeight = cardHeight;
    _screenHeight = screenHeight;
    self.backgroundColor = background;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = NO;
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    _screen = [[UIView alloc] initWithFrame:CGRectMake(0, 0, kPreviewWidth, screenHeight)];
    _screen.backgroundColor = background;
    _screen.clipsToBounds = YES;
    _screen.layer.anchorPoint = CGPointZero;
    [self addSubview:_screen];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (CGFloat)scale {
    return self.bounds.size.width > 0 ? self.bounds.size.width / kPreviewWidth : 1;
}

- (CGFloat)shownScreenHeight {
    return _cardHeight / [self scale];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat scale = [self scale];
    _screen.bounds = CGRectMake(0, 0, kPreviewWidth, _screenHeight);
    _screen.layer.position = CGPointZero;
    _screen.transform = CGAffineTransformMakeScale(scale, scale);
}

// A parent that clips with rounded corners gets a hairline, so the preview reads as a screen edge.
- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    UIView *parent = self.superview;
    if (!parent.clipsToBounds || parent.layer.cornerRadius <= 0) return;
    parent.layer.borderWidth = 1;
    parent.layer.borderColor = [UIColor colorWithRed:0.18 green:0.19 blue:0.2 alpha:1].CGColor;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) return;
    if (_shown) return;
    _shown = YES;
    [self firstShown];
}

// An override point in Chroma: the base does nothing.
- (void)firstShown {}

- (void)setPinFocus:(CGFloat)pinFocus {
    _pinFocus = pinFocus;
}

- (UIView *)ring {
    if (!_ring) {
        _ring = [[UIView alloc] initWithFrame:CGRectInset(self.bounds, 4, 4)];
        _ring.userInteractionEnabled = NO;
        _ring.layer.borderWidth = 2;
        _ring.layer.borderColor = SGGreen().CGColor;
        _ring.layer.cornerRadius = 12;
        _ring.alpha = 0;
        [self addSubview:_ring];
    }
    return _ring;
}

- (NSUInteger)ringTurn { return _ringTurn; }

- (void)ringOff {
    _ringTurn++;
    [UIView animateWithDuration:0.15 animations:^{ self.ring.alpha = 0; }];
}

// After the delay the ring comes on, unless something rang in between (a newer change wins).
- (void)ringSoon:(void (^)(void))ringSoon in:(NSTimeInterval)seconds {
    [self ringOff];
    NSUInteger turn = _ringTurn;
    __weak SGRSettingsPreview *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SGRSettingsPreview *strongSelf = weakSelf;
        if (!strongSelf || strongSelf->_ringTurn != turn) return;
        strongSelf.ring.alpha = 1;
        if (ringSoon) ringSoon();
    });
}

- (void)watchKeys:(NSArray<NSString *> *)keys changed:(void (^)(NSString *key))changed {
    _keys = [keys copy];
    _values = valuesForKeys(keys);
    _changed = [changed copy];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(defaultsChanged)
                                              name:NSUserDefaultsDidChangeNotification object:nil];
}

- (void)defaultsChanged {
    dispatch_async(dispatch_get_main_queue(), ^{ [self readKeys]; });
}

// The new values are read at once; the last key that differs is the one reported, as Chroma does.
- (void)readKeys {
    NSDictionary *values = valuesForKeys(_keys);
    NSString *changed = nil;
    for (NSString *key in _keys) {
        if ([values[key] isEqual:_values[key]]) continue;
        changed = key;
    }
    _values = values;
    if (changed && _changed) _changed(changed);
}

@end
