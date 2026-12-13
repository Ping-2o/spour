// Search redesign: suggestions as chips under the field, the typed part of each in the accent colour.
// A chip is a capsule of glass; tapping one hands its text back through the row's onPick.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

static const CGFloat kChipHeight = 32;
static const CGFloat kChipGap = 8;

@interface SGRSuggestChip ()
@property (nonatomic, strong) UILabel *label;
@end

@implementation SGRSuggestChip

- (instancetype)initWithText:(NSString *)text typed:(NSString *)typed {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _suggestion = [text copy];
    self.layer.cornerRadius = kChipHeight / 2;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];

    _label = [UILabel new];
    _label.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    _label.userInteractionEnabled = NO;
    NSMutableAttributedString *attributed = [[NSMutableAttributedString alloc] initWithString:text ?: @""];
    [attributed addAttribute:NSForegroundColorAttributeName value:SGRSecondary() range:NSMakeRange(0, attributed.length)];
    if (typed.length) {
        NSRange range = [text rangeOfString:typed options:NSCaseInsensitiveSearch];
        if (range.location != NSNotFound) [attributed addAttribute:NSForegroundColorAttributeName value:SGRPrimary() range:range];
    }
    _label.attributedText = attributed;
    [self addSubview:_label];
    self.accessibilityLabel = text;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize size = [self.label sizeThatFits:CGSizeMake(CGFLOAT_MAX, self.bounds.size.height)];
    self.label.frame = CGRectMake(12, round(CGRectGetMidY(self.bounds) - size.height / 2), MIN(size.width, self.bounds.size.width - 24), size.height);
}

- (CGSize)sizeThatFits:(CGSize)size {
    CGSize label = [self.label sizeThatFits:CGSizeMake(CGFLOAT_MAX, kChipHeight)];
    return CGSizeMake(ceil(label.width) + 24, kChipHeight);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.12 animations:^{
        self.alpha = highlighted ? 0.6 : 1;
    }];
}

@end

@implementation SGRSuggestChips

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.showsHorizontalScrollIndicator = NO;
    self.showsVerticalScrollIndicator = NO;
    self.alwaysBounceHorizontal = YES;
    self.contentInset = UIEdgeInsetsMake(0, SGRSideMargin, 0, SGRSideMargin);
    return self;
}

- (void)show:(NSArray<NSString *> *)texts typed:(NSString *)typed {
    self.texts = texts;
    self.typed = typed;
    for (UIView *sub in self.subviews.copy) [sub removeFromSuperview];
    CGFloat x = 0;
    for (NSString *text in texts) {
        SGRSuggestChip *chip = [[SGRSuggestChip alloc] initWithText:text typed:typed];
        CGSize size = [chip sizeThatFits:CGSizeMake(CGFLOAT_MAX, kChipHeight)];
        chip.frame = CGRectMake(x, 0, size.width, kChipHeight);
        [chip addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:chip];
        x += size.width + kChipGap;
    }
    self.contentSize = CGSizeMake(MAX(0, x - kChipGap), kChipHeight);
}

- (void)tapped:(SGRSuggestChip *)chip {
    if (self.onPick) self.onPick(chip.suggestion);
}

- (BOOL)touchesShouldCancelInContentView:(UIView *)view {
    return YES;
}

@end
