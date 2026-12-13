#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "PlayerQueue.h"

@implementation SGRQueueBarWatcher
- (instancetype)init {
    self = [super init];
    if (self) SGAddPlayerStateObserver(self);
    return self;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (self.onChange) self.onChange(state);
}
@end

@implementation SGRQueueTransitionRow {
    UILabel *_label;
    NSArray<NSLayoutConstraint *> *_content;
    NSLayoutConstraint *_collapsed;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _label = [UILabel new];
    _label.font = SGRFont(UIFontTextStyleFootnote, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityLarge);
    _label.textColor = SGRSecondary();
    _label.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:_label];
    _content = @[
        [_label.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:SGRSideMargin],
        [_label.trailingAnchor constraintLessThanOrEqualToAnchor:self.trailingAnchor constant:-SGRSideMargin],
        [_label.topAnchor constraintEqualToAnchor:self.topAnchor constant:SGRGrid],
        [_label.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-SGRGrid / 2],
    ];
    _collapsed = [self.heightAnchor constraintEqualToConstant:0];
    [self setShown:YES];
    return self;
}

- (void)setShown:(BOOL)shown {
    self.hidden = !shown;
    _label.hidden = !shown;
    if (shown) {
        [_collapsed setActive:NO];
        [NSLayoutConstraint activateConstraints:_content];
    } else {
        [NSLayoutConstraint deactivateConstraints:_content];
        [_collapsed setActive:YES];
    }
}

- (UILabel *)label {
    return _label;
}
@end
