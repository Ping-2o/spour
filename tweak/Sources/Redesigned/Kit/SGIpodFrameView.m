#import "SGIpodFrameView.h"

@implementation SGIpodFrameView {
    UIView *_bodyView;
    CAGradientLayer *_shade;
    UIView *_glass;
    UIView *_paper;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    _bodyView = [UIView new];
    _bodyView.backgroundColor = [UIColor colorWithWhite:0.92 alpha:1];
    [self addSubview:_bodyView];
    _shade = [CAGradientLayer layer];
    _shade.colors = @[(id)[UIColor colorWithWhite:0 alpha:0.16].CGColor, (id)UIColor.clearColor.CGColor];
    [_bodyView.layer addSublayer:_shade];
    _glass = [UIView new];
    _glass.backgroundColor = [UIColor colorWithWhite:0 alpha:0.04];
    _glass.layer.borderColor = [UIColor colorWithWhite:0 alpha:0.08].CGColor;
    _glass.layer.borderWidth = 1;
    [_bodyView addSubview:_glass];
    _paper = [UIView new];
    _paper.backgroundColor = UIColor.whiteColor;
    [_glass addSubview:_paper];
    _lit = YES;
    return self;
}

- (CGFloat)deviceRadius { return 18; }

- (void)showShadow:(BOOL)shadow {
    [super showShadow:shadow];
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds
                                                      cornerRadius:[self deviceRadius]].CGPath;
}

- (void)setBody:(UIColor *)body {
    _body = body;
    _bodyView.backgroundColor = body;
}

- (void)setLit:(BOOL)lit {
    [self setLit:lit animated:NO];
}

- (void)setLit:(BOOL)lit animated:(BOOL)animated {
    _lit = lit;
    void (^change)(void) = ^{
        self->_paper.alpha = lit ? 1 : 0.45;
        self->_glass.alpha = lit ? 1 : 0.6;
    };
    if (animated) [UIView animateWithDuration:0.2 animations:change]; else change();
}

- (void)drawShade {
    _shade.frame = _bodyView.bounds;
}

- (void)setScreen:(UIView *)screen {
    [super setScreen:screen];
    if (screen) [_glass addSubview:screen];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat radius = [self deviceRadius];
    _bodyView.frame = bounds;
    _bodyView.layer.cornerRadius = radius;
    _bodyView.clipsToBounds = YES;
    _glass.frame = CGRectInset(bounds, 10, 10);
    _glass.layer.cornerRadius = radius - 6;
    _paper.frame = _glass.bounds;
    self.screen.frame = _glass.bounds;
    self.screen.layer.cornerRadius = radius - 6;
    [self drawShade];
}

@end
