#import "SGDeviceFrameView.h"

@interface SGDeviceFrameView ()
@property (nonatomic, strong) CAShapeLayer *ringLayer;
@property (nonatomic, strong) CAShapeLayer *gapLayer;
@end

@implementation SGDeviceFrameView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _ringWidth = 2;
    _ringGap = 4;
    _gapLayer = [CAShapeLayer layer];
    _gapLayer.fillColor = UIColor.clearColor.CGColor;
    _gapLayer.strokeColor = [UIColor colorWithWhite:1 alpha:0.10].CGColor;
    [self.layer addSublayer:_gapLayer];
    _ringLayer = [CAShapeLayer layer];
    _ringLayer.fillColor = UIColor.clearColor.CGColor;
    _ringLayer.strokeColor = [UIColor colorWithWhite:1 alpha:0.22].CGColor;
    [self.layer addSublayer:_ringLayer];
    return self;
}

- (CGFloat)deviceRadius { return 12; }

- (void)showShadow:(BOOL)shadow {
    self.shadowed = shadow;
}

- (void)setShadowed:(BOOL)shadowed {
    _shadowed = shadowed;
    self.layer.shadowOpacity = shadowed ? 0.45f : 0.f;
    self.layer.shadowRadius = 18;
    self.layer.shadowOffset = CGSizeMake(0, 10);
    self.layer.shadowColor = UIColor.blackColor.CGColor;
}

- (void)setRingWidth:(CGFloat)ringWidth {
    _ringWidth = ringWidth;
    [self setNeedsLayout];
}

- (void)setRingGap:(CGFloat)ringGap {
    _ringGap = ringGap;
    [self setNeedsLayout];
}

- (void)setSelected:(BOOL)selected {
    [self setSelected:selected animated:NO];
}

- (void)setSelected:(BOOL)selected animated:(BOOL)animated {
    _selected = selected;
    void (^change)(void) = ^{
        self.ringLayer.strokeColor = (selected ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.22]).CGColor;
        self.ringLayer.lineWidth = selected ? self.ringWidth * 1.5 : self.ringWidth;
    };
    if (animated) [UIView animateWithDuration:0.25 animations:change]; else change();
}

- (void)setPressed:(BOOL)pressed {
    [self setPressed:pressed animated:NO];
}

- (void)setPressed:(BOOL)pressed animated:(BOOL)animated {
    _pressed = pressed;
    void (^change)(void) = ^{
        self.transform = pressed ? CGAffineTransformMakeScale(0.97, 0.97) : CGAffineTransformIdentity;
    };
    if (animated) [UIView animateWithDuration:0.18 animations:change]; else change();
}

- (void)setScreen:(UIView *)screen {
    [_screen removeFromSuperview];
    _screen = screen;
    if (!screen) return;
    screen.userInteractionEnabled = NO;
    [self insertSubview:screen atIndex:0];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat radius = [self deviceRadius];
    self.layer.cornerRadius = radius;
    self.screen.frame = bounds;
    self.screen.layer.cornerRadius = radius;
    self.screen.clipsToBounds = YES;

    CGFloat ring = CGRectGetWidth(bounds) + self.ringGap * 2;
    CGRect ringRect = CGRectInset(bounds, -(self.ringGap + self.ringWidth) / 2, -(self.ringGap + self.ringWidth) / 2);
    self.ringLayer.frame = bounds;
    self.ringLayer.path = [UIBezierPath bezierPathWithRoundedRect:ringRect
                                                    cornerRadius:radius + (self.ringGap + self.ringWidth) / 2].CGPath;
    self.ringLayer.lineWidth = self.ringWidth;
    self.gapLayer.frame = bounds;
    self.gapLayer.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(bounds, -self.ringGap / 2, -self.ringGap / 2)
                                                   cornerRadius:radius + self.ringGap / 2].CGPath;
    self.gapLayer.lineWidth = self.ringGap;
    (void)ring;
}

@end
