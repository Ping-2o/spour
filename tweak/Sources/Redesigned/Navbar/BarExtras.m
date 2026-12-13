// The smaller pieces of the tab bar: see BarExtras.h. Ported from Chroma's SGRBarConnectSeen,
// SGRBarCornerOwner, SGRBarHint, SGRBarImitationLens, SGRBareCoverView, SGRCapsulePressWatcher,
// SGRMarqueeFade, SGRBarEditOp, SGRBarTitlesWatch and SGRBarShaderPreview.
#import "Core/SGCore.h"
#import "BarExtras.h"
#import "BarEditor.h"
#import "Navbar.h"
#import "Redesigned/Kit/SGRTokens.h"
#import <MediaPlayer/MediaPlayer.h>

NSNotificationName const SGRBarTitlesDidChangeNotification = @"spotifyglass.redesign.barTitlesDidChange";

#pragma mark - models

@implementation SGRBarConnectSeen
@end

@implementation SGRBarCornerOwner
@end

#pragma mark - SGRBarHint

@implementation SGRBarHint {
    __weak UIView *_view;
    double _pull;
}

- (instancetype)initWithView:(UIView *)view {
    if (!(self = [super init])) return nil;
    _view = view;
    return self;
}

// The follow is a fraction of the pull, capped to the view's own height, so the hint leans but
// never leaves its row.
- (void)track:(double)pull about:(CGPoint)point {
    _pull = pull;
    UIView *view = _view;
    if (!view) return;
    CGFloat limit = MAX(12, CGRectGetHeight(view.bounds));
    CGFloat x = MAX(-limit, MIN(limit, pull * 0.5));
    view.transform = CGAffineTransformMakeTranslation(x, 0);
}

- (void)letGoWhenStill:(void (^)(void))completion {
    UIView *view = _view;
    if (!view) { if (completion) completion(); return; }
    [UIView animateWithDuration:0.45 delay:0.15 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        view.transform = CGAffineTransformIdentity;
    } completion:^(BOOL finished) {
        if (completion) completion();
    }];
    _pull = 0;
}

- (void)letGo {
    [self letGoWhenStill:nil];
}

@end

#pragma mark - SGRBarImitationLens

@implementation SGRBarImitationLens {
    __weak UIView *_bar;
    __weak UIView *_tabRow;
    UIView *_lens;
    __weak UIView *_window;
    __weak UIView *_row;
    UIImageView *_hole;
    UIView *_plug;
    BOOL _on;
    unsigned long long _moves;
    CGRect _tabFrame;
}

- (instancetype)initInBar:(UIView *)bar over:(UIView *)over tabRow:(UIView *)tabRow {
    if (!(self = [super init])) return nil;
    _bar = bar;
    _tabRow = tabRow;
    _window = over;
    _row = tabRow;

    _lens = [[UIView alloc] initWithFrame:CGRectZero];
    _lens.userInteractionEnabled = NO;
    _lens.clipsToBounds = YES;
    _lens.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.85];
    [over addSubview:_lens];

    _hole = [[UIImageView alloc] initWithFrame:CGRectZero];
    _hole.contentMode = UIViewContentModeTopLeft;
    [_lens addSubview:_hole];

    _plug = [UIView new];
    _plug.backgroundColor = [UIColor colorWithWhite:0.1 alpha:0.9];
    _plug.layer.cornerRadius = 10;
    [over addSubview:_plug];
    _lens.hidden = _plug.hidden = YES;
    return self;
}

- (UIView *)view { return _lens; }
- (UIView *)row { return _row; }
- (BOOL)busy { return _on; }

- (UIImage *)rowImage {
    UIView *row = _row;
    if (!row || CGRectIsEmpty(row.bounds)) return nil;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:row.bounds.size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [row.layer renderInContext:context.CGContext];
    }];
}

- (void)cutHole:(CGSize)size {
    _hole.image = [self rowImage];
    _hole.frame = CGRectMake(0, 0, size.width, size.height);
    _lens.layer.cornerRadius = MIN(size.height, size.width) / 2;
}

// The lens shows the row under it, moved the other way, so the tab under the window reads the
// same as on the bar but a size larger.
- (void)place:(CGPoint)point size:(CGSize)size dragged:(BOOL)dragged {
    CGRect frame = CGRectMake(point.x - size.width / 2, point.y - size.height / 2, size.width, size.height);
    _lens.frame = frame;
    CGPoint inRow = [_lens.superview convertPoint:frame.origin toView:_row];
    _hole.frame = CGRectMake(-inRow.x, -inRow.y, _hole.image.size.width, _hole.image.size.height);
    _lens.alpha = dragged ? 0.9 : 1;
    _moves++;
}

- (void)magnify:(BOOL)magnify {
    _lens.transform = magnify ? CGAffineTransformMakeScale(1.06, 1.06) : CGAffineTransformIdentity;
}

- (void)downAt:(CGRect)frame {
    _tabFrame = frame;
    _on = YES;
    _lens.hidden = _plug.hidden = NO;
    _plug.frame = frame;
    [self place:CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame)) size:frame.size dragged:NO];
    [self magnify:YES];
}

- (void)followX:(double)x lo:(double)lo hi:(double)hi {
    if (!_on) return;
    CGPoint point = CGPointMake((CGFloat)MAX(lo, MIN(x, hi)), CGRectGetMidY(_tabFrame));
    [self place:point size:_tabFrame.size dragged:YES];
}

- (void)upTo:(CGRect)frame {
    if (!_on) return;
    _on = NO;
    [self magnify:NO];
    [UIView animateWithDuration:0.22 animations:^{
        [self place:CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame)) size:frame.size dragged:NO];
        self->_lens.alpha = 0;
        self->_plug.alpha = 0;
    } completion:^(BOOL finished) {
        self->_lens.hidden = self->_plug.hidden = YES;
        self->_lens.alpha = self->_plug.alpha = 1;
    }];
}

@end

#pragma mark - SGRBareCoverView

@implementation SGRBareCoverView

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.contentMode = UIViewContentModeScaleAspectFill;
    self.clipsToBounds = YES;
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(songChanged)
                                                 name:@"spotifyglass.redesign.nowPlayingArtworkDidChange" object:nil];
    [self songChanged];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)songChanged {
    MPMediaItemArtwork *artwork = [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo[MPMediaItemPropertyArtwork];
    CGSize size = self.bounds.size;
    self.image = artwork && size.width > 0 ? [artwork imageWithSize:size] : nil;
}

@end

#pragma mark - SGRCapsulePressWatcher

@implementation SGRCapsulePressWatcher {
    BOOL _down;
    void (^_pressed)(BOOL);
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_down) return;
    _down = YES;
    self.state = UIGestureRecognizerStateBegan;
    if (_pressed) _pressed(YES);
}

- (void)lift {
    if (!_down) return;
    _down = NO;
    self.state = UIGestureRecognizerStateEnded;
    if (_pressed) _pressed(NO);
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self lift];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [self lift];
}

- (void)reset {
    _down = NO;
    [super reset];
}

- (BOOL)canPreventGestureRecognizer:(UIGestureRecognizer *)recognizer { return NO; }
- (BOOL)canBePreventedByGestureRecognizer:(UIGestureRecognizer *)recognizer { return NO; }

- (void (^)(BOOL))pressed { return _pressed; }
- (void)setPressed:(void (^)(BOOL))pressed { _pressed = pressed; }

@end

#pragma mark - SGRMarqueeFade

@implementation SGRMarqueeFade

+ (Class)layerClass {
    return CAGradientLayer.class;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.startPoint = CGPointMake(0, 0.5);
    gradient.endPoint = CGPointMake(1, 0.5);
    gradient.locations = @[@0, @0.12, @0.88, @1];
    gradient.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.whiteColor.CGColor,
                        (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor];
    return self;
}

@end

#pragma mark - SGRBarEditOp

@interface SGRBarEditOp ()
@property (nonatomic, readwrite) NSInteger kind;
@property (nonatomic, copy, readwrite) NSString *ref;
@property (nonatomic, readwrite) BOOL after;
@end

@implementation SGRBarEditOp

+ (instancetype)op:(NSInteger)kind ref:(NSString *)ref after:(BOOL)after {
    SGRBarEditOp *op = [SGRBarEditOp new];
    op.kind = kind;
    op.ref = ref;
    op.after = after;
    return op;
}

// Compared between drag passes so the same drop is not applied twice.
- (NSString *)signature {
    return [NSString stringWithFormat:@"%ld:%@:%d:%ld:%ld", (long)_kind, _ref ?: @"", _after, (long)_edge, (long)_value];
}

@end

#pragma mark - SGRBarTitlesWatch

@implementation SGRBarTitlesWatch

- (void)playerStateDidChange:(SPTPlayerState *)state {
    [self playerDidReport:state];
}

- (void)playerDidReport:(id)report {
    SPTPlayerState *state = [report isKindOfClass:NSClassFromString(@"SPTPlayerState")] ? report : nil;
    SPTPlayerTrack *track = state.track;
    NSDictionary *info = @{@"title": track.trackTitle ?: @"", @"artist": track.artistName ?: @""};
    [[NSNotificationCenter defaultCenter] postNotificationName:SGRBarTitlesDidChangeNotification object:self userInfo:info];
}

@end

#pragma mark - SGRBarShaderPreview

@implementation SGRBarShaderPreview {
    UIView *_stage;
    SGRBarEditorCanvas *_canvas;
    BOOL _ready;
    BOOL _paused;
    NSString *_identifier;
    void (^_becameReady)(void);
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.clipsToBounds = YES;
    _stage = [UIView new];
    [self addSubview:_stage];

    SGRBarEditorModel *model = [[SGRBarEditorModel alloc] initWithLayout:SGRNavbarBarLayout() entries:SGRNavbarEntries() artists:0];
    _canvas = [[SGRBarEditorCanvas alloc] initWithModel:model plain:YES];
    _canvas.shaderPreview = YES;
    __weak typeof(self) weakSelf = self;
    _canvas.shaderReady = ^{
        SGRBarShaderPreview *strong = weakSelf;
        if (!strong) return;
        strong->_ready = YES;
        if (strong->_becameReady) strong->_becameReady();
    };
    [_stage addSubview:_canvas];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _stage.frame = self.bounds;
    _canvas.frame = self.bounds;
}

- (NSString *)identifier { return _identifier; }

- (void)setIdentifier:(NSString *)identifier {
    _identifier = [identifier copy];
    _canvas.shaderIdentifier = _identifier;
}

- (BOOL)paused { return _paused; }

- (void)setPaused:(BOOL)paused {
    _paused = paused;
    _canvas.shaderResting = paused;
    if (paused) [_canvas restShader];
}

- (BOOL)ready { return _ready; }

- (void (^)(void))becameReady { return _becameReady; }
- (void)setBecameReady:(void (^)(void))becameReady { _becameReady = becameReady; }

@end
