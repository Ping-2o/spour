#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "PlayerFill.h"

@implementation SGRFillShape {
    NSInteger _kind;
    CALayer *_backdrop, *_film;
    BOOL _flat;
}

- (instancetype)initWithKind:(NSInteger)kind {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _kind = kind;
    self.userInteractionEnabled = NO;
    self.backgroundColor = UIColor.clearColor;
    _backdrop = [CALayer layer];
    [self.layer addSublayer:_backdrop];
    _film = [CALayer layer];
    [self.layer addSublayer:_film];
    [self sgr_colors];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)sgr_colors {
    _flat = SGRReduceTransparency();
    UIColor *film = _kind == 1 ? SGRAccent() : SGRPrimary();
    _film.backgroundColor = film.CGColor;
    _backdrop.backgroundColor = _flat ? film.CGColor : [film colorWithAlphaComponent:0.22].CGColor;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [NSNotificationCenter.defaultCenter removeObserver:self];
    if (!self.window) return;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(artworkChanged)
                                              name:SGRNowPlayingArtworkDidChangeNotification object:nil];
    [self sgr_colors];
}

- (void)artworkChanged {
    [self sgr_colors];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self sgr_colors];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _backdrop.frame = self.bounds;
    _film.frame = self.bounds;
    CGFloat radius = CGRectGetHeight(self.bounds) / 2;
    _backdrop.cornerRadius = radius;
    _film.cornerRadius = radius;
    [CATransaction commit];
}

@end
