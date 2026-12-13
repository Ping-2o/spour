#import "SGSongDayHeader.h"

static const CGFloat kSide = 20;
static const CGFloat kRight = 8;
static const CGFloat kRow = 44;
static const CGFloat kLabelHeight = 22;

@implementation SGSongDayHeader

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _label = [UILabel new];
    _label.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _label.textColor = UIColor.secondaryLabelColor;
    [self addSubview:_label];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    _label.frame = CGRectMake(kSide, CGRectGetHeight(bounds) - kLabelHeight - 6,
                              MAX(0, CGRectGetWidth(bounds) - kSide - kRight), kLabelHeight);
}

- (UICollectionViewLayoutAttributes *)preferredLayoutAttributesFittingAttributes:
    (UICollectionViewLayoutAttributes *)attributes {
    UICollectionViewLayoutAttributes *fit = [attributes copy];
    CGRect frame = fit.frame;
    frame.size.height = kRow;
    fit.frame = frame;
    return fit;
}

@end
