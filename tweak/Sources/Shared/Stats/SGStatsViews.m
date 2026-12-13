#import "SGStatsViews.h"
#import "SGStatsModels.h"
#import "Stats.h"
#import "Settings/SGPageStyle.h"

#pragma mark - SGStatsGlassButton

@implementation SGStatsGlassButton

+ (instancetype)buttonWithSymbol:(NSString *)symbol label:(NSString *)label {
    SGStatsGlassButton *button = [SGStatsGlassButton buttonWithType:UIButtonTypeSystem];
    if (symbol) [button setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    if (label) [button setTitle:label forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    button.tintColor = UIColor.whiteColor;
    button.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    return button;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = CGRectGetHeight(self.bounds) / 2;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.6 : 1;
}

- (void)setEnabled:(BOOL)enabled {
    [super setEnabled:enabled];
    self.alpha = enabled ? 1 : 0.35;
}

@end

#pragma mark - SGStatsControls

@interface SGStatsControls ()
@property (nonatomic, readwrite) UISegmentedControl *segments;
@property (nonatomic, readwrite) SGStatsGlassButton *previous;
@property (nonatomic, readwrite) SGStatsGlassButton *next;
@end

@implementation SGStatsControls

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _segments = [[UISegmentedControl alloc] initWithItems:@[ @"Week", @"Month", @"Year" ]];
        _previous = [SGStatsGlassButton buttonWithSymbol:@"chevron.left" label:nil];
        _next = [SGStatsGlassButton buttonWithSymbol:@"chevron.right" label:nil];
        [self addSubview:_previous];
        [self addSubview:_segments];
        [self addSubview:_next];
    }
    return self;
}

- (void)showRange:(NSString *)range field:(UIColor *)field {
    self.range = range;
    self.segments.selectedSegmentTintColor = field ?: SGGreen();
    self.previous.tintColor = field ?: UIColor.whiteColor;
    self.next.tintColor = field ?: UIColor.whiteColor;
}

- (NSString *)range {
    switch (self.segments.selectedSegmentIndex) {
        case 1: return @"Month";
        case 2: return @"Year";
        default: return @"Week";
    }
}

- (void)setRange:(NSString *)range {
    self.segments.selectedSegmentIndex = [range isEqualToString:@"Month"] ? 1 : [range isEqualToString:@"Year"] ? 2 : 0;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    self.previous.frame = CGRectMake(0, 0, 36, height);
    self.next.frame = CGRectMake(width - 36, 0, 36, height);
    self.segments.frame = CGRectMake(44, 0, MAX(0, width - 88), height);
    self.previous.layer.cornerRadius = height / 2;
    self.next.layer.cornerRadius = height / 2;
}

@end

#pragma mark - SGStatsBarsView

@interface SGStatsBarsView () <UIGestureRecognizerDelegate>
@end

@implementation SGStatsBarsView

+ (UIFont *)markFont {
    return [UIFont systemFontOfSize:9 weight:UIFontWeightMedium];
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(scrubbed:)]];
    }
    return self;
}

- (void)setBuckets:(NSArray<SGStatsBucket *> *)buckets { _buckets = [buckets copy]; [self setNeedsDisplay]; }
- (void)setSelected:(NSInteger)selected { _selected = selected; [self setNeedsDisplay]; }

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return self.buckets.count > 0;
}

- (NSInteger)indexAt:(CGFloat)x {
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0 || !self.buckets.count) return 0;
    NSInteger index = (NSInteger)(x / width * self.buckets.count);
    return MAX(0, MIN((NSInteger)self.buckets.count - 1, index));
}

- (void)pick:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.buckets.count) return;
    self.selected = index;
    if (self.picked) self.picked(index);
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    [self pick:[self indexAt:[tap locationInView:self].x]];
}

- (void)scrubbed:(UIPanGestureRecognizer *)pan {
    CGPoint point = [pan locationInView:self];
    if (pan.state == UIGestureRecognizerStateBegan || pan.state == UIGestureRecognizerStateChanged) [self pick:[self indexAt:point.x]];
}

- (void)drawRect:(CGRect)rect {
    if (!self.buckets.count) return;
    int64_t most = 1;
    for (SGStatsBucket *bucket in self.buckets) most = MAX(most, bucket.ms);
    CGFloat width = CGRectGetWidth(rect) / self.buckets.count;
    CGFloat height = CGRectGetHeight(rect) - 14;
    for (NSInteger i = 0; i < (NSInteger)self.buckets.count; i++) {
        SGStatsBucket *bucket = self.buckets[(NSUInteger)i];
        CGFloat share = (CGFloat)bucket.ms / most;
        CGFloat bar = MAX(2, height * share);
        CGRect frame = CGRectMake(width * i + width * 0.18, height - bar, width * 0.64, bar);
        UIColor *color;
        if (bucket.future) color = [UIColor colorWithWhite:1 alpha:0.12];
        else if (i == self.selected) color = SGGreen();
        else if (bucket.current) color = [SGGreen() colorWithAlphaComponent:0.6];
        else color = [UIColor colorWithWhite:1 alpha:0.4];
        [color setFill];
        [[UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:2] fill];
        if (bucket.mark.length) {
            NSDictionary *attributes = @{ NSFontAttributeName: [SGStatsBarsView markFont], NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.5] };
            CGSize size = [bucket.mark sizeWithAttributes:attributes];
            [bucket.mark drawAtPoint:CGPointMake(width * i + (width - size.width) / 2, height + 2) withAttributes:attributes];
        }
    }
}

@end

#pragma mark - SGStatsClockView

@implementation SGStatsClockView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        _hours = @[];
    }
    return self;
}

- (void)setHours:(NSArray<NSNumber *> *)hours { _hours = [hours copy]; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    int64_t most = 1;
    for (NSNumber *hour in self.hours) most = MAX(most, hour.longLongValue);
    CGFloat width = CGRectGetWidth(rect) / 24;
    CGFloat height = CGRectGetHeight(rect) - 12;
    for (NSInteger i = 0; i < (NSInteger)self.hours.count && i < 24; i++) {
        CGFloat share = (CGFloat)self.hours[(NSUInteger)i].longLongValue / most;
        CGFloat bar = MAX(1, height * share);
        CGRect frame = CGRectMake(width * i + 1, height - bar, MAX(1, width - 2), bar);
        [[SGGreen() colorWithAlphaComponent:0.35 + 0.65 * share] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:1] fill];
    }
    NSDictionary *attributes = @{ NSFontAttributeName: [UIFont systemFontOfSize:9], NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.4] };
    for (NSInteger hour = 0; hour < 24; hour += 6) {
        NSString *label = [NSString stringWithFormat:@"%ld", (long)hour];
        [label drawAtPoint:CGPointMake(width * hour, height + 1) withAttributes:attributes];
    }
}

@end

#pragma mark - SGStatsMonthBars

@implementation SGStatsMonthBars

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        self.contentMode = UIViewContentModeRedraw;
        _months = @[];
        _count = 12;
    }
    return self;
}

- (void)setMonths:(NSArray<NSNumber *> *)months { _months = [months copy]; [self setNeedsDisplay]; }
- (void)setFirst:(NSInteger)first { _first = first; [self setNeedsDisplay]; }
- (void)setCount:(NSInteger)count { _count = count; [self setNeedsDisplay]; }
- (void)setFrom:(NSInteger)from { _from = from; [self setNeedsDisplay]; }
- (void)setTo:(NSInteger)to { _to = to; [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    NSInteger count = MAX((NSInteger)1, self.count);
    int64_t most = 1;
    for (NSInteger i = 0; i < count; i++) {
        NSInteger index = self.first + i;
        if (index >= 0 && index < (NSInteger)self.months.count) most = MAX(most, self.months[(NSUInteger)index].longLongValue);
    }
    CGFloat width = CGRectGetWidth(rect) / count;
    CGFloat height = CGRectGetHeight(rect);
    for (NSInteger i = 0; i < count; i++) {
        NSInteger index = self.first + i;
        int64_t value = index >= 0 && index < (NSInteger)self.months.count ? self.months[(NSUInteger)index].longLongValue : 0;
        CGFloat bar = MAX(1, height * (CGFloat)value / most);
        BOOL inside = index >= self.from && index <= self.to;
        CGRect frame = CGRectMake(width * i + 1, height - bar, MAX(1, width - 2), bar);
        [(inside ? SGGreen() : [UIColor colorWithWhite:1 alpha:0.18]) setFill];
        [[UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:1] fill];
    }
}

@end

#pragma mark - SGStatsMonthStrip

@interface SGStatsMonthStrip () <UIGestureRecognizerDelegate>
@property (nonatomic) NSInteger first;
@property (nonatomic) NSInteger last;
@property (nonatomic) NSInteger from;
@property (nonatomic) NSInteger to;
@property (nonatomic, strong) NSArray<NSNumber *> *months;
@property (nonatomic, strong) UIView *startHandle;
@property (nonatomic, strong) UIView *endHandle;
@property (nonatomic, strong) UISelectionFeedbackGenerator *feedback;
@end

@implementation SGStatsMonthStrip

+ (CGFloat)height { return 44; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.clearColor;
        _feedback = [UISelectionFeedbackGenerator new];
        _startHandle = [self handle];
        _endHandle = [self handle];
        [self addSubview:_startHandle];
        [self addSubview:_endHandle];
        [self addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)]];
        [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    }
    return self;
}

- (UIView *)handle {
    UIView *handle = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 12)];
    handle.backgroundColor = SGGreen();
    handle.layer.cornerRadius = 6;
    handle.userInteractionEnabled = NO;
    return handle;
}

- (void)showMonths:(NSArray<NSNumber *> *)months first:(NSInteger)first last:(NSInteger)last {
    self.months = months;
    _first = first;
    self.last = last;
    [self setNeedsDisplay];
    [self setNeedsLayout];
}

- (void)pickFrom:(NSInteger)from to:(NSInteger)to scroll:(BOOL)scroll {
    self.from = MAX(_first, MIN(from, self.last));
    self.to = MAX(self.from, MIN(to, self.last));
    [self setNeedsLayout];
    if (scroll) [self setNeedsDisplay];
}

- (CGFloat)xOf:(NSInteger)month {
    NSInteger span = MAX((NSInteger)1, self.last - _first);
    return 8 + (CGRectGetWidth(self.bounds) - 16) * (CGFloat)(month - _first) / span;
}

- (NSInteger)monthAt:(CGFloat)x {
    NSInteger span = MAX((NSInteger)1, self.last - _first);
    CGFloat share = (x - 8) / MAX(1, CGRectGetWidth(self.bounds) - 16);
    return _first + (NSInteger)llround(share * span);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat y = (CGRectGetHeight(self.bounds) - 12) / 2;
    self.startHandle.center = CGPointMake([self xOf:self.from], y + 6);
    self.endHandle.center = CGPointMake([self xOf:self.to], y + 6);
}

- (void)moveEdgeTo:(NSInteger)month start:(BOOL)start {
    month = MAX(_first, MIN(month, self.last));
    if (start) self.from = MIN(month, self.to);
    else self.to = MAX(month, self.from);
    [self setNeedsLayout];
    [self.feedback selectionChanged];
    if (self.changed) self.changed();
}

- (void)dragged:(UIPanGestureRecognizer *)pan {
    NSInteger month = [self monthAt:[pan locationInView:self].x];
    BOOL start = fabs([pan locationInView:self].x - [self xOf:self.from]) < fabs([pan locationInView:self].x - [self xOf:self.to]);
    if (pan.state == UIGestureRecognizerStateBegan || pan.state == UIGestureRecognizerStateChanged) [self moveEdgeTo:month start:start];
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    NSInteger month = [self monthAt:[tap locationInView:self].x];
    [self moveEdgeTo:month start:labs(month - self.from) < labs(month - self.to)];
}

- (void)accessibilityIncrement { [self moveEdgeTo:self.to + 1 start:NO]; }
- (void)accessibilityDecrement { [self moveEdgeTo:self.to - 1 start:NO]; }

- (void)drawRect:(CGRect)rect {
    CGFloat y = CGRectGetMidY(rect);
    [[UIColor colorWithWhite:1 alpha:0.15] setFill];
    UIBezierPath *line = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(8, y - 1, CGRectGetWidth(rect) - 16, 2) cornerRadius:1];
    [line fill];
    CGRect span = CGRectMake([self xOf:self.from], y - 2, MAX(2, [self xOf:self.to] - [self xOf:self.from]), 4);
    [SGGreen() setFill];
    [[UIBezierPath bezierPathWithRoundedRect:span cornerRadius:2] fill];
    NSDictionary *attributes = @{ NSFontAttributeName: [UIFont systemFontOfSize:10], NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.45] };
    NSInteger step = MAX((NSInteger)1, (self.last - _first) / 6);
    for (NSInteger month = _first; month <= self.last; month += step) {
        NSString *label = [NSString stringWithFormat:@"%ld", (long)(month % 12 + 1)];
        [label drawAtPoint:CGPointMake([self xOf:month] - 4, y + 10) withAttributes:attributes];
    }
}

@end
