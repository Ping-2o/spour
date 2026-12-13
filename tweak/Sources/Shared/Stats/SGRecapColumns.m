#import "SGRecapColumns.h"

@interface SGRecapColumns ()
@property (nonatomic, strong) NSMutableArray<UILabel *> *nameLabels;
@property (nonatomic, strong) NSMutableArray<UILabel *> *valueLabels;
@end

@implementation SGRecapColumns

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        _values = @[];
        _labels = @[];
        _valueTexts = @[];
        _accent = UIColor.whiteColor;
        _highlight = -1;
        _nameLabels = [NSMutableArray array];
        _valueLabels = [NSMutableArray array];
    }
    return self;
}

- (void)setValues:(NSArray<NSNumber *> *)values { _values = [values copy]; [self paint]; }
- (void)setLabels:(NSArray<NSString *> *)labels { _labels = [labels copy]; [self build]; }
- (void)setValueTexts:(NSArray<NSString *> *)valueTexts { _valueTexts = [valueTexts copy]; [self build]; }
- (void)setAccent:(UIColor *)accent { _accent = accent; [self paint]; }
- (void)setHighlight:(NSInteger)highlight { _highlight = highlight; [self paint]; }
- (void)setGrown:(BOOL)grown { _grown = grown; [self setNeedsDisplay]; }

- (void)build {
    for (UILabel *label in self.nameLabels) [label removeFromSuperview];
    for (UILabel *label in self.valueLabels) [label removeFromSuperview];
    [self.nameLabels removeAllObjects];
    [self.valueLabels removeAllObjects];
    for (NSInteger i = 0; i < (NSInteger)self.labels.count; i++) {
        UILabel *name = [UILabel new];
        name.text = self.labels[(NSUInteger)i];
        name.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
        name.textColor = [UIColor colorWithWhite:1 alpha:0.55];
        name.textAlignment = NSTextAlignmentCenter;
        [self addSubview:name];
        [self.nameLabels addObject:name];

        UILabel *value = [UILabel new];
        value.text = i < (NSInteger)self.valueTexts.count ? self.valueTexts[(NSUInteger)i] : nil;
        value.font = [UIFont systemFontOfSize:11 weight:UIFontWeightSemibold];
        value.textColor = UIColor.whiteColor;
        value.textAlignment = NSTextAlignmentCenter;
        [self addSubview:value];
        [self.valueLabels addObject:value];
    }
    [self setNeedsLayout];
    [self setNeedsDisplay];
}

- (void)paint {
    [self setNeedsDisplay];
}

- (CGRect)barFrame:(NSInteger)index grown:(BOOL)grown {
    NSInteger count = MAX((NSInteger)1, (NSInteger)self.values.count);
    CGFloat width = CGRectGetWidth(self.bounds) / count;
    int64_t most = 1;
    for (NSNumber *value in self.values) most = MAX(most, value.longLongValue);
    double share = index < (NSInteger)self.values.count ? (double)self.values[(NSUInteger)index].longLongValue / most : 0;
    if (!grown) share = 0;
    CGFloat bottom = CGRectGetHeight(self.bounds) - 34;
    CGFloat height = MAX(3, MAX(0, bottom - 18) * share);
    return CGRectMake(width * index + width * 0.22, bottom - height, width * 0.56, height);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    NSInteger count = MAX((NSInteger)1, (NSInteger)self.nameLabels.count);
    CGFloat width = CGRectGetWidth(self.bounds) / count;
    for (NSInteger i = 0; i < (NSInteger)self.nameLabels.count; i++) {
        self.nameLabels[(NSUInteger)i].frame = CGRectMake(width * i, CGRectGetHeight(self.bounds) - 14, width, 12);
        self.valueLabels[(NSUInteger)i].frame = CGRectMake(width * i, CGRectGetHeight(self.bounds) - 30, width, 14);
    }
}

- (void)drawRect:(CGRect)rect {
    int64_t most = 0;
    for (NSNumber *value in self.values) most = MAX(most, value.longLongValue);
    for (NSInteger i = 0; i < (NSInteger)self.values.count; i++) {
        CGRect bar = [self barFrame:i grown:self.grown];
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:bar cornerRadius:2];
        BOOL lit = self.highlight >= 0 ? i == self.highlight : self.values[(NSUInteger)i].longLongValue == most;
        [(lit ? self.accent : [self.accent colorWithAlphaComponent:0.35]) setFill];
        [path fill];
    }
}

- (void)growAfter:(NSTimeInterval)delay {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(MAX(0, delay) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [UIView animateWithDuration:0.5 animations:^{
            self.grown = YES;
        }];
    });
}

@end
