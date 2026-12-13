#import "SGSongLyricsView.h"

static const CGFloat kSide = 24;
static const CGFloat kGap = 10;

@implementation SGSongLyricsView {
    UIScrollView *_scroll;
    UILabel *_note;
    NSArray<UILabel *> *_labels;
    NSArray<NSNumber *> *_starts;
    NSInteger _current;
    CAGradientLayer *_fade;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.clipsToBounds = YES;
    _scroll = [[UIScrollView alloc] initWithFrame:self.bounds];
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.alwaysBounceVertical = YES;
    [self addSubview:_scroll];
    _fade = [CAGradientLayer layer];
    _fade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.blackColor.CGColor,
                     (id)UIColor.blackColor.CGColor, (id)UIColor.clearColor.CGColor];
    _fade.locations = @[@0, @0.12, @0.88, @1];
    _scroll.layer.mask = _fade;
    _note = [UILabel new];
    _note.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _note.textColor = [UIColor.secondaryLabelColor colorWithAlphaComponent:0.8];
    _note.numberOfLines = 0;
    _note.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_note];
    _labels = @[];
    _starts = @[];
    _current = -1;
    return self;
}

- (UIFont *)lineFont {
    UIFont *font = [UIFont systemFontOfSize:19 weight:UIFontWeightSemibold];
    if (@available(iOS 13, *)) {
        UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
        if (descriptor) font = [UIFont fontWithDescriptor:descriptor size:19];
    }
    return font;
}

- (void)setNote:(NSString *)note {
    _note.text = note;
    [self setNeedsLayout];
}

- (void)setLines:(NSArray<NSString *> *)lines starts:(NSArray<NSNumber *> *)starts {
    for (UILabel *label in _labels) [label removeFromSuperview];
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    for (NSString *line in lines) {
        UILabel *label = [UILabel new];
        label.text = line;
        label.font = [self lineFont];
        label.numberOfLines = 0;
        label.textAlignment = NSTextAlignmentCenter;
        label.textColor = [UIColor colorWithWhite:1 alpha:0.45];
        [_scroll addSubview:label];
        [labels addObject:label];
    }
    _labels = labels;
    _starts = starts ?: @[];
    _current = -1;
    [self setNeedsLayout];
}

- (void)setPosition:(double)position animated:(BOOL)animated {
    NSInteger index = -1;
    for (NSUInteger i = 0; i < _starts.count; i++) {
        if (_starts[i].doubleValue <= position) index = (NSInteger)i; else break;
    }
    if (index == _current) return;
    _current = index;
    [UIView animateWithDuration:animated ? 0.25 : 0 animations:^{
        for (NSUInteger i = 0; i < self->_labels.count; i++) {
            UILabel *label = self->_labels[i];
            label.textColor = (NSInteger)i == index ? UIColor.whiteColor : [UIColor colorWithWhite:1 alpha:0.4];
            label.transform = (NSInteger)i == index ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.96, 0.96);
        }
    }];
    if (index >= 0 && index < (NSInteger)_labels.count) {
        UILabel *label = _labels[index];
        CGFloat y = label.frame.origin.y - (_scroll.bounds.size.height - label.frame.size.height) / 2;
        y = MAX(-_scroll.adjustedContentInset.top, MIN(y, _scroll.contentSize.height - _scroll.bounds.size.height + _scroll.adjustedContentInset.bottom));
        [_scroll setContentOffset:CGPointMake(0, y) animated:animated];
    }
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width - 2 * kSide;
    _note.frame = CGRectMake(kSide, 0, width, [_note sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
    CGFloat top = CGRectGetMaxY(_note.frame) + 12;
    _scroll.frame = CGRectMake(0, top, self.bounds.size.width, MAX(0, self.bounds.size.height - top));
    _fade.frame = _scroll.bounds;
    CGFloat y = 8;
    for (UILabel *label in _labels) {
        CGFloat height = [label sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height;
        label.frame = CGRectMake(kSide, y, width, height);
        y += height + kGap;
    }
    _scroll.contentSize = CGSizeMake(self.bounds.size.width, y + 8);
}

@end
