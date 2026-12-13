#import "SGRDigitRoll.h"

@implementation SGRDigitRoll {
    NSString *_text;
    NSMutableArray<UILabel *> *_characters;
    NSMutableArray<UILabel *> *_slots;
    UIFont *_font;
    UIColor *_color;
    NSTimeInterval _changedAt;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _characters = [NSMutableArray array];
    _slots = [NSMutableArray array];
    _font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _color = UIColor.labelColor;
    _alignment = NSTextAlignmentLeft;
    self.clipsToBounds = YES;
    self.userInteractionEnabled = NO;
    return self;
}

- (UILabel *)slotFor:(NSUInteger)index {
    return index < _slots.count ? _slots[index] : nil;
}

- (NSArray<NSValue *> *)framesFor:(NSString *)text {
    NSMutableArray<NSValue *> *frames = [NSMutableArray array];
    CGFloat x = 0;
    for (NSUInteger i = 0; i < text.length; i++) {
        NSString *character = [text substringWithRange:NSMakeRange(i, 1)];
        CGSize size = [character sizeWithAttributes:@{NSFontAttributeName: _font}];
        [frames addObject:[NSValue valueWithCGRect:CGRectMake(x, 0, ceil(size.width), CGRectGetHeight(self.bounds))]];
        x += ceil(size.width);
    }
    return frames;
}

- (void)showText:(NSString *)text font:(UIFont *)font color:(UIColor *)color animated:(BOOL)animated {
    text = text ?: @"";
    _text = text.copy;
    _font = font ?: _font;
    _color = color ?: _color;
    _changedAt = [NSDate timeIntervalSinceReferenceDate];
    NSUInteger count = text.length;
    while (_slots.count < count) {
        UILabel *label = [UILabel new];
        label.textAlignment = NSTextAlignmentCenter;
        label.clipsToBounds = YES;
        [self addSubview:label];
        [_slots addObject:label];
    }
    for (NSUInteger i = 0; i < _slots.count; i++) {
        UILabel *slot = _slots[i];
        BOOL used = i < count;
        NSString *character = used ? [text substringWithRange:NSMakeRange(i, 1)] : @"";
        BOOL changed = used && ![slot.text isEqualToString:character];
        slot.text = character;
        slot.font = _font;
        slot.textColor = _color;
        slot.hidden = !used;
        if (!changed) continue;
        if (!animated) continue;
        // The new character comes in from below while the old one leaves above it.
        CABasicAnimation *slide = [CABasicAnimation animationWithKeyPath:@"transform.translation.y"];
        slide.fromValue = @(CGRectGetHeight(self.bounds) * 0.6);
        slide.toValue = @0;
        slide.duration = 0.18;
        [slot.layer addAnimation:slide forKey:@"roll"];
    }
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    NSArray<NSValue *> *frames = [self framesFor:_text ?: @""];
    CGFloat total = frames.count ? CGRectGetMaxX(frames.lastObject.CGRectValue) : 0;
    CGFloat offset = 0;
    if (_alignment == NSTextAlignmentCenter) offset = (CGRectGetWidth(self.bounds) - total) / 2;
    else if (_alignment == NSTextAlignmentRight) offset = CGRectGetWidth(self.bounds) - total;
    for (NSUInteger i = 0; i < frames.count; i++) {
        CGRect frame = frames[i].CGRectValue;
        frame.origin.x += offset;
        _slots[i].frame = frame;
    }
}

@end
