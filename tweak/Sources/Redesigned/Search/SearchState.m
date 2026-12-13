// Search redesign: the colour behind Search and where it comes from.
//
// The top result's artwork is the page's colour: SGRSearchState reads its average off the main thread
// (one pixel, drawn with Core Graphics, so no UIKit and no bitmap is touched off the main thread) and
// hands the ambient a dark page colour and a brighter glow of the same hue. The ambient is three
// radial glows over a base; the newest one fades in while the old one fades out, and repeated results
// with no artwork are counted (noneStreak) so a page of text does not flicker the colour away.
//
// Threading: the state and the ambient are main thread only; only the one-pixel read runs off it.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

BOOL SGRSearchOn(NSString *key) {
    if (!SGEnabled(SGRKeySearchResults)) return NO;
    return SGEnabled(key);
}

#pragma mark - glow

@implementation SGRSearchGlowView
+ (Class)layerClass {
    return CAGradientLayer.class;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.type = kCAGradientLayerRadial;
    gradient.startPoint = CGPointMake(0.5, 0.5);
    gradient.endPoint = CGPointMake(1, 1);
    gradient.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.5].CGColor, (id)UIColor.clearColor.CGColor];
    gradient.locations = @[@0, @1];
    return self;
}

- (void)setColor:(UIColor *)color {
    CAGradientLayer *gradient = (CAGradientLayer *)self.layer;
    gradient.colors = @[(id)[color colorWithAlphaComponent:0.55].CGColor, (id)[color colorWithAlphaComponent:0].CGColor];
}
@end

#pragma mark - ambient

@interface SGRSearchAmbient ()
@property (nonatomic, strong) UIView *base;
@property (nonatomic, strong) NSArray<SGRSearchGlowView *> *glows;
@property (nonatomic) BOOL lit;
@end

@implementation SGRSearchAmbient

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    self.accessibilityElementsHidden = YES;
    self.clipsToBounds = YES;
    _base = [UIView new];
    _base.userInteractionEnabled = NO;
    [self addSubview:_base];
    NSMutableArray *glows = [NSMutableArray array];
    for (NSUInteger i = 0; i < 3; i++) {
        SGRSearchGlowView *glow = [SGRSearchGlowView new];
        glow.alpha = 0;
        [self addSubview:glow];
        [glows addObject:glow];
    }
    _glows = glows;
    _front = 0;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.base.frame = self.bounds;
    CGSize size = self.bounds.size;
    CGFloat side = MAX(size.width, size.height) * 1.15;
    NSArray<NSValue *> *centres = @[
        [NSValue valueWithCGPoint:CGPointMake(size.width * 0.18, size.height * 0.16)],
        [NSValue valueWithCGPoint:CGPointMake(size.width * 0.86, size.height * 0.30)],
        [NSValue valueWithCGPoint:CGPointMake(size.width * 0.45, size.height * 0.78)],
    ];
    [self.glows enumerateObjectsUsingBlock:^(SGRSearchGlowView *glow, NSUInteger index, BOOL *stop) {
        CGPoint centre = centres[index].CGPointValue;
        glow.bounds = CGRectMake(0, 0, side, side);
        glow.center = centre;
    }];
}

- (void)showPage:(UIColor *)page glow:(UIColor *)glow {
    BOOL first = !self.lit;
    self.base.backgroundColor = page ?: SGRNeutralField();
    self.lit = YES;
    if (first || SGRReduceMotion()) {
        SGRSearchGlowView *front = self.glows[self.front % self.glows.count];
        [front setColor:glow ?: page ?: SGRNeutralField()];
        for (NSUInteger i = 0; i < self.glows.count; i++) self.glows[i].alpha = self.glows[i] == front ? 1 : 0;
        return;
    }
    NSUInteger next = (self.front + 1) % self.glows.count;
    SGRSearchGlowView *leaving = self.glows[self.front % self.glows.count];
    SGRSearchGlowView *entering = self.glows[next];
    [entering setColor:glow ?: page ?: SGRNeutralField()];
    entering.alpha = 0;
    [UIView animateWithDuration:SGRCrossfade animations:^{
        leaving.alpha = 0;
        entering.alpha = 1;
    }];
    self.front = next;
}
@end

#pragma mark - one pixel of an image

static UIColor *averageColorOf(UIImage *image) {
    CGImageRef bitmap = image.CGImage;
    if (!bitmap) return nil;
    unsigned char pixel[4] = {0, 0, 0, 255};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!context) return nil;
    CGContextSetInterpolationQuality(context, kCGInterpolationLow);
    CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), bitmap);
    CGContextRelease(context);
    return [UIColor colorWithRed:pixel[0] / 255.0 green:pixel[1] / 255.0 blue:pixel[2] / 255.0 alpha:1];
}

// The page stays dark whatever the artwork: its hue is kept and its brightness held low, so white text
// and the glass over it keep their contrast. The glow is the same hue, brighter and a little richer.
static void pageAndGlowFrom(UIColor *colour, UIColor **page, UIColor **glow) {
    CGFloat hue = 0, saturation = 0, brightness = 0, alpha = 1;
    if (![colour getHue:&hue saturation:&saturation brightness:&brightness alpha:&alpha]) {
        *page = SGRNeutralField();
        *glow = [UIColor colorWithWhite:0.35 alpha:1];
        return;
    }
    *page = [UIColor colorWithHue:hue saturation:MIN(0.7, saturation) brightness:0.12 alpha:1];
    *glow = [UIColor colorWithHue:hue saturation:MIN(0.8, saturation * 0.9 + 0.1) brightness:MIN(0.6, brightness * 0.7 + 0.2) alpha:1];
}

#pragma mark - state

@implementation SGRSearchState

+ (instancetype)stateIn:(UIView *)container {
    static char key;
    SGRSearchState *state = objc_getAssociatedObject(container, &key);
    if (!state) {
        state = [SGRSearchState new];
        state.container = container;
        objc_setAssociatedObject(container, &key, state, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    return state;
}

- (void)layoutIn:(UIView *)container {
    if (!SGRSearchOn(SGRKeySearchAmbient)) {
        self.ambient.hidden = YES;
        return;
    }
    if (!self.ambient) {
        self.ambient = [[SGRSearchAmbient alloc] initWithFrame:container.bounds];
        self.ambient.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [container insertSubview:self.ambient atIndex:0];
        // The ambient paints the whole page itself, base and glows, so the page's own fill can go.
        container.backgroundColor = UIColor.clearColor;
    }
    if (self.ambient.superview != container) [container insertSubview:self.ambient atIndex:0];
    self.ambient.hidden = NO;
    if (!CGRectEqualToRect(self.ambient.frame, container.bounds)) self.ambient.frame = container.bounds;
    if (self.glow && !self.glowShown) {
        [self.ambient showPage:self.page glow:self.glow];
        self.glowShown = YES;
    }
}

- (void)applyImage:(UIImage *)image {
    if (!image) {
        self.noneStreak++;
        return;
    }
    if (image == self.applied) return;
    self.applied = image;
    NSUInteger token = ++self.pending;
    self.noneStreak = 0;
    __weak SGRSearchState *weakSelf = self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        UIColor *average = averageColorOf(image);
        dispatch_async(dispatch_get_main_queue(), ^{
            SGRSearchState *state = weakSelf;
            if (!state || state.pending != token) return;
            if (!average) {
                state.noneStreak++;
                return;
            }
            UIColor *page = nil, *glow = nil;
            pageAndGlowFrom(average, &page, &glow);
            state.page = page;
            state.glow = glow;
            state.glowShown = NO;
            [state.ambient showPage:page glow:glow];
            state.glowShown = YES;
        });
    });
}
@end

#pragma mark - the top result's artwork

static UIImage *imageIn(UIView *view, UIView *root, NSUInteger depth, NSUInteger *seen) {
    if (*seen > 4000 || depth > 24) return nil;
    (*seen)++;
    if ([view isKindOfClass:UIImageView.class]) {
        UIImage *image = ((UIImageView *)view).image;
        CGSize size = view.bounds.size;
        CGPoint origin = [view convertPoint:CGPointZero toView:root];
        BOOL high = origin.y < root.bounds.size.height * 0.7;
        if (image && high && size.width >= 56 && size.height >= 56) return image;
    }
    for (UIView *sub in view.subviews) {
        UIImage *found = imageIn(sub, root, depth + 1, seen);
        if (found) return found;
    }
    return nil;
}

UIImage *SGRSearchTopImage(UIView *root) {
    if (!root) return nil;
    NSUInteger seen = 0;
    return imageIn(root, root, 0, &seen);
}
