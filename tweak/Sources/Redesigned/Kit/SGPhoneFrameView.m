#import "SGPhoneFrameView.h"

@implementation SGPhoneFrameView {
    UIView *_window;
    UIView *_art;
    UIView *_contact;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = [UIColor colorWithWhite:0.09 alpha:1];
    _window = [UIView new];
    _window.backgroundColor = UIColor.blackColor;
    [self addSubview:_window];
    _art = [UIView new];
    _art.clipsToBounds = YES;
    [_window addSubview:_art];
    _contact = [UIView new];
    _contact.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1];
    _contact.layer.cornerRadius = 2;
    [self addSubview:_contact];
    [self showShadow:YES];
    return self;
}

- (CGFloat)deviceRadius { return 44; }

- (void)showShadow:(BOOL)shadow {
    [super showShadow:shadow];
    self.layer.shadowPath = [UIBezierPath bezierPathWithRoundedRect:self.bounds
                                                      cornerRadius:[self deviceRadius]].CGPath;
}

- (void)setScreen:(UIView *)screen {
    for (UIView *view in _art.subviews) [view removeFromSuperview];
    [super setScreen:screen];
    if (screen) [_art addSubview:screen];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGFloat radius = [self deviceRadius];
    _window.frame = CGRectInset(bounds, 5, 5);
    _window.layer.cornerRadius = radius - 5;
    _window.clipsToBounds = YES;
    _art.frame = _window.bounds;
    _art.layer.cornerRadius = radius - 5;
    _contact.frame = CGRectMake((CGRectGetWidth(bounds) - 52) / 2, 9, 52, 5);
    UIView *screen = self.screen;
    screen.frame = _art.bounds;
    screen.layer.cornerRadius = radius - 5;
}

@end
