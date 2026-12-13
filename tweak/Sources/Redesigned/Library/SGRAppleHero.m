#import "Core/SGCore.h"
#import "SGRAppleHero.h"

static const CGFloat kSide = 20;
static const CGFloat kCardHeight = 210;
static const CGFloat kDiscSide = 140;

@implementation SGRAppleHero {
    UIView *_shadow;
    UIView *_card;
    UIView *_tallHost;
    UIImageView *_tallPicture;
    UIImageView *_tallMirror;
    UIImageView *_photoLayer;
    UIImageView *_motionHost;
    CAGradientLayer *_tallFade;
    CAGradientLayer *_motionFade;
    CAGradientLayer *_glowAbove;
    NSUInteger _photoGeneration;
    BOOL _photoDrawn;
    BOOL _coverShown;
    BOOL _told;
    id _motion;
}

@synthesize cover = _cover;
@synthesize tall = _tall;
@synthesize photo = _photo;
@synthesize seen = _seen;
@synthesize disc = _disc;
@synthesize pageColor = _pageColor;
@synthesize pictureShown = _pictureShown;
@synthesize shown = _shown;

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.clipsToBounds = YES;
    self.backgroundColor = UIColor.clearColor;

    _shadow = [UIView new];
    _shadow.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
    _shadow.layer.cornerRadius = 24;
    [self addSubview:_shadow];

    _photoLayer = [UIImageView new];
    _photoLayer.contentMode = UIViewContentModeScaleAspectFill;
    _photoLayer.clipsToBounds = YES;
    _photoLayer.alpha = 0;
    [self addSubview:_photoLayer];

    _tallHost = [UIView new];
    _tallHost.clipsToBounds = YES;
    [self addSubview:_tallHost];
    _tallPicture = [UIImageView new];
    _tallPicture.contentMode = UIViewContentModeScaleAspectFill;
    [_tallHost addSubview:_tallPicture];
    _tallMirror = [UIImageView new];
    _tallMirror.contentMode = UIViewContentModeScaleAspectFill;
    _tallMirror.transform = CGAffineTransformMakeScale(1, -1);
    [_tallHost addSubview:_tallMirror];
    _tallFade = [CAGradientLayer layer];
    _tallFade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor];
    [_tallHost.layer addSublayer:_tallFade];

    _card = [UIView new];
    _card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    _card.layer.cornerRadius = 18;
    _card.clipsToBounds = YES;
    [self addSubview:_card];

    _motionHost = [UIImageView new];
    _motionHost.contentMode = UIViewContentModeScaleAspectFill;
    _motionHost.clipsToBounds = YES;
    _motionHost.alpha = 0;
    [_card addSubview:_motionHost];
    _motionFade = [CAGradientLayer layer];
    _motionFade.colors = @[(id)UIColor.clearColor.CGColor, (id)[UIColor colorWithWhite:0 alpha:0.4].CGColor];
    [_motionHost.layer addSublayer:_motionFade];

    _glowAbove = [CAGradientLayer layer];
    _glowAbove.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.clearColor.CGColor];
    [self.layer insertSublayer:_glowAbove atIndex:0];

    _tallFadeFrom = 0.6;
    _limit = 300;
    _titleTop = 120;
    _cardAboveTitle = 0;
    _discTuck = 0.5;
    _topReach = 0;
    _photoFocus = CGPointMake(0.5, 0.5);
    _coverShown = YES;
    return self;
}

#pragma mark - geometry

- (CGFloat)heroWidth { return CGRectGetWidth(self.bounds); }
- (CGFloat)heroScale { return MIN(1, [self heroWidth] / 390.0); }
- (CGFloat)tuckMove { return _discTuck * 60 * [self heroScale]; }

- (CGRect)centredCard {
    CGFloat width = MAX(0, [self heroWidth] - 2 * kSide);
    return CGRectMake(kSide, _titleTop, width, kCardHeight * [self heroScale]);
}

- (CGRect)cardBesideDisc {
    CGRect card = [self centredCard];
    return CGRectOffset(card, -[self tuckMove], 0);
}

- (CGRect)cardFrame {
    if (_cardLeading.size.width > 0) return _cardLeading;
    return [self centredCard];
}

- (CGRect)discFrame {
    CGRect card = [self cardFrame];
    CGFloat side = kDiscSide * [self heroScale];
    return CGRectMake(CGRectGetMaxX(card) - side * 0.35 + [self tuckMove],
                      CGRectGetMidY(card) - side / 2, side, side);
}

- (CGRect)tallFrame {
    CGFloat top = _topReach;
    return CGRectMake(0, top, [self heroWidth], MAX(0, CGRectGetHeight(self.bounds) - top));
}

- (CGFloat)tallFadeTop {
    return CGRectGetMinY([self tallFrame]) + _tallFadeFrom * CGRectGetHeight([self tallFrame]);
}

- (CGFloat)pictureFoot { return CGRectGetHeight(self.bounds) - _tallFootExtra; }
- (UIColor *)fadeColor { return _pageColor ?: UIColor.blackColor; }
- (id)shownTall { return _tall; }

- (BOOL)showsPicture { return _photoLayer.image != nil; }
- (BOOL)showsMotion { return _motion != nil; }
- (BOOL)motionPending { return _motion != nil && !_motionInView; }

#pragma mark - content

- (void)setCover:(UIImage *)cover {
    _cover = cover;
    _tallPicture.image = cover;
    _tallMirror.image = cover;
    _coverShown = cover != nil;
    [self setNeedsLayout];
}

- (void)setTall:(id)tall {
    _tall = tall;
    if ([tall isKindOfClass:UIView.class]) {
        [(_tallHost) addSubview:tall];
        [self setNeedsLayout];
    }
}

- (void)setPhoto:(UIImage *)photo {
    _photo = photo;
    _photoDrawn = NO;
    [self drawPhotoIfNeeded];
}

- (void)setPhotoFocus:(CGPoint)photoFocus {
    _photoFocus = photoFocus;
    _photoLayer.layer.anchorPoint = photoFocus;
    [self setNeedsLayout];
}

- (void)setDisc:(UIView *)disc animated:(BOOL)animated {
    [_disc removeFromSuperview];
    _disc = disc;
    if (!disc) return;
    [self addSubview:disc];
    disc.frame = [self discFrame];
    if (animated) {
        disc.alpha = 0;
        [UIView animateWithDuration:0.25 animations:^{ disc.alpha = 1; }];
    }
}

- (void)setDiscTuck:(CGFloat)discTuck {
    _discTuck = discTuck;
    [self setNeedsLayout];
}

- (void)setTopReach:(CGFloat)topReach {
    _topReach = topReach;
    [self setNeedsLayout];
}

- (void)setLimit:(CGFloat)limit {
    _limit = limit;
    [self setNeedsLayout];
}

- (void)setTitleTop:(CGFloat)titleTop {
    _titleTop = titleTop;
    [self setNeedsLayout];
}

- (void)setCardLeading:(CGRect)cardLeading {
    _cardLeading = cardLeading;
    [self setNeedsLayout];
}

- (void)setCardAboveTitle:(CGFloat)cardAboveTitle {
    _cardAboveTitle = cardAboveTitle;
    [self setNeedsLayout];
}

- (void)setPageColor:(UIColor *)pageColor {
    _pageColor = pageColor;
    [self paintColors];
}

- (void)paintColors {
    _glowAbove.colors = @[(id)[self fadeColor].CGColor, (id)UIColor.clearColor.CGColor];
    _glowAbove.locations = @[@0, @1];
    [self setNeedsLayout];
}

#pragma mark - showing

- (void)showMode:(BOOL)tall {
    _tallHost.hidden = !tall;
    _card.hidden = tall;
}

- (void)fadeIn:(BOOL)animated {
    self.alpha = 0;
    void (^show)(void) = ^{ self.alpha = 1; };
    if (animated) [UIView animateWithDuration:0.3 animations:show]; else show();
    [self tell];
}

- (void)dissolve:(id)sender {
    [UIView animateWithDuration:0.25 animations:^{ self.alpha = 0; }];
}

- (void)growFromCard {
    _tallHost.frame = [self cardFrame];
    [UIView animateWithDuration:0.35 animations:^{ self->_tallHost.frame = [self tallFrame]; }];
}

- (void)tell {
    if (_told) return;
    _told = YES;
    if (_shown) _shown();
}

- (void)drawMirrorIfNeeded {
    _tallMirror.image = _tallPicture.image;
}

- (void)drawPhotoIfNeeded {
    if (_photoDrawn) return;
    _photoDrawn = YES;
    _photoLayer.image = _photo;
    _photoGeneration++;
    if (_photo && _pictureShown) _pictureShown();
}

- (void)showDrawn:(id)view of:(id)other generation:(NSUInteger)generation {
    if (generation != _photoGeneration) return;
    if ([view isKindOfClass:UIImage.class]) _tallPicture.image = view;
}

- (void)pageSourceFor:(id)page done:(void (^)(id))done {
    if (done) done(nil);
}

- (id)sourceFor:(id)item read:(BOOL)read { return nil; }

#pragma mark - motion

- (void)playMotion:(id)motion {
    _motion = motion;
    if ([motion isKindOfClass:UIImage.class]) _motionHost.image = motion;
    [self updateMotion];
}

- (void)attachMotion:(id)motion looper:(id)looper {
    [self playMotion:motion];
}

- (void)stopMotion {
    _motion = nil;
    _motionHost.image = nil;
    _motionHost.alpha = 0;
}

- (void)makeMotionHost {
    if (!_motionHost.superview) [_card addSubview:_motionHost];
}

- (void)placeMotion {
    _motionHost.frame = _card.bounds;
    _motionFade.frame = _motionHost.bounds;
}

- (void)fadeOutPhotoStill {
    [UIView animateWithDuration:0.25 animations:^{ self->_photoLayer.alpha = 0; }];
}

- (void)setMotionInView:(BOOL)inView {
    _motionInView = inView;
    [self updateMotion];
}

- (void)setMotionHeld:(BOOL)held {
    _motionHeld = held;
    [self updateMotion];
}

- (void)updateMotionSoon { [self updateMotion]; }

- (void)updateMotion {
    BOOL show = _motionInView && !_motionHeld && _motion != nil;
    [UIView animateWithDuration:0.25 animations:^{ self->_motionHost.alpha = show ? 1 : 0; }];
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context {
    [self updateMotion];
}

#pragma mark - layout

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self drawPhotoIfNeeded];
    [self drawMirrorIfNeeded];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _glowAbove.frame = bounds;

    CGRect card = [self cardFrame];
    _card.frame = card;
    _shadow.frame = CGRectInset(card, 8, 12);
    _shadow.layer.cornerRadius = _card.layer.cornerRadius;

    _tallHost.frame = [self tallFrame];
    _tallPicture.frame = _tallHost.bounds;
    _tallMirror.frame = CGRectMake(0, CGRectGetHeight(_tallHost.bounds), CGRectGetWidth(_tallHost.bounds),
                                   CGRectGetHeight(_tallHost.bounds));
    _tallFade.frame = CGRectMake(0, [self tallFadeTop] - CGRectGetMinY([self tallFrame]),
                                CGRectGetWidth(_tallHost.bounds),
                                CGRectGetMaxY(_tallHost.bounds) - [self tallFadeTop]);

    _photoLayer.frame = CGRectMake(0, 0, CGRectGetWidth(bounds), [self pictureFoot]);
    _photoLayer.layer.anchorPoint = _photoFocus;
    _disc.frame = [self discFrame];
    [self placeMotion];
}

@end
