// The message pill on the bar: see MessagePill.h. Ported from Chroma's SGRMessagePill; the
// folding and the follow timer are read from its ivars (label, bar, shown, follow, waits,
// foldedText) and the copy from the strings.
#import "MessagePill.h"
#import "Redesigned/Kit/SGRTokens.h"

@implementation SGRMessagePill {
    BOOL _shown;
    UILabel *_label;
    __weak UIView *_bar;
    NSTimer *_follow;
    NSUInteger _waits;
    NSString *_foldedText;
}

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.userInteractionEnabled = NO;
    self.alpha = 0;
    self.isAccessibilityElement = YES;

    _label = [UILabel new];
    _label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    _label.textColor = SGRPrimary();
    _label.textAlignment = NSTextAlignmentCenter;
    _label.numberOfLines = 1;
    [self addSubview:_label];
    return self;
}

- (UILabel *)label { return _label; }
- (UIView *)bar { return _bar; }

- (void)setBar:(UIView *)bar {
    _bar = bar;
    [self setNeedsLayout];
}

- (BOOL)shown { return _shown; }

- (void)setShown:(BOOL)shown {
    if (_shown == shown) return;
    _shown = shown;
    if (shown) {
        if (!_follow) {
            _follow = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30.0 target:self selector:@selector(followTick:) userInfo:nil repeats:YES];
        }
        [UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
            self.alpha = 1;
            self.transform = CGAffineTransformIdentity;
        } completion:nil];
    } else {
        [_follow invalidate];
        _follow = nil;
        [UIView animateWithDuration:0.22 animations:^{
            self.alpha = 0;
            self.transform = CGAffineTransformMakeTranslation(0, 6);
        } completion:^(BOOL finished) {
            self->_label.text = nil;
        }];
    }
}

- (NSTimer *)follow { return _follow; }

- (void)setFollow:(NSTimer *)follow {
    [_follow invalidate];
    _follow = follow;
}

- (NSUInteger)waits { return _waits; }
- (void)setWaits:(NSUInteger)waits { _waits = waits; }

- (NSString *)foldedText { return _foldedText; }

// A long message keeps its start and its end, with an ellipsis where the middle was: the tab's
// name at the front and the sentence's point at the back.
- (void)setFoldedText:(NSString *)text {
    _foldedText = [text copy];
    if (text.length <= 44) {
        _label.text = text;
    } else {
        NSUInteger head = 24, tail = 16;
        _label.text = [NSString stringWithFormat:@"%@…%@", [text substringToIndex:head], [text substringFromIndex:text.length - tail]];
    }
    self.accessibilityLabel = text;
    [self setNeedsLayout];
}

- (void)followTick:(NSTimer *)timer {
    if (!_bar) {
        [self setShown:NO];
        return;
    }
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _label.frame = CGRectInset(self.bounds, 14, 6);
    self.layer.cornerRadius = CGRectGetHeight(self.bounds) / 2;
    if (_bar && self.superview) {
        CGRect bar = [_bar convertRect:_bar.bounds toView:self.superview];
        CGSize size = [self sizeThatFits:CGSizeMake(CGRectGetWidth(bar) - 48, 26)];
        self.frame = CGRectMake(CGRectGetMidX(bar) - size.width / 2, CGRectGetMinY(bar) - size.height - 6, size.width, size.height);
    }
}

- (CGSize)sizeThatFits:(CGSize)size {
    CGSize label = [_label sizeThatFits:CGSizeMake(size.width - 28, 20)];
    return CGSizeMake(MIN(size.width, ceil(label.width) + 28), 26);
}

- (void)dealloc {
    [_follow invalidate];
}

@end
