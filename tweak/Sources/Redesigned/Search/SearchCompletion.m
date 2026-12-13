// Search redesign: the rest of a query in the field. The typed text is Spotify's; this draws what the
// field would complete it to, in the secondary colour, with a small button that accepts it. The view
// takes no touch of its own except on that button, so the field keeps the caret and the keyboard.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

@implementation SGRCompletionView

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.userInteractionEnabled = YES;
    self.backgroundColor = UIColor.clearColor;

    _label = [UILabel new];
    _label.textColor = SGRTertiary();
    _label.font = SGRFont(UIFontTextStyleBody, UIFontWeightRegular, UIContentSizeCategoryLarge);
    _label.userInteractionEnabled = NO;
    [self addSubview:_label];

    _button = [UIControl new];
    _button.accessibilityLabel = @"Accept suggestion";
    _button.accessibilityTraits = UIAccessibilityTraitButton;
    [_button addTarget:self action:@selector(down) forControlEvents:UIControlEventTouchDown];
    [_button addTarget:self action:@selector(up) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchUpOutside | UIControlEventTouchCancel];
    [_button addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    UIImageView *arrow = [UIImageView new];
    if (@available(iOS 13.0, *)) arrow.image = [UIImage systemImageNamed:@"arrow.up.left"];
    arrow.tintColor = SGRSecondary();
    arrow.contentMode = UIViewContentModeScaleAspectFit;
    arrow.tag = 1;
    [_button addSubview:arrow];
    [self addSubview:_button];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat buttonSide = 28;
    self.button.frame = CGRectMake(CGRectGetMaxX(self.bounds) - buttonSide, round(CGRectGetMidY(self.bounds) - buttonSide / 2), buttonSide, buttonSide);
    UIImageView *arrow = [self.button viewWithTag:1];
    arrow.frame = CGRectInset(self.button.bounds, 6, 6);
    self.label.frame = CGRectMake(self.textInset, 0, MAX(0, CGRectGetMinX(self.button.frame) - SGRGrid - self.textInset), self.bounds.size.height);
}

- (void)down {
    self.button.alpha = 0.5;
}

- (void)up {
    self.button.alpha = 1;
}

- (void)tapped {
    if (self.accept) self.accept();
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self.button || [hit isDescendantOfView:self.button] ? hit : nil;
}

@end
