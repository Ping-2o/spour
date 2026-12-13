// Search redesign: the filter chips as one lens. The kinds sit in a scroll with a fade at either end,
// the picked one is a segment, and a thumb slides under it instead of every chip carrying its own
// capsule. Picking one hands its id back through onPick.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

static const CGFloat kSegmentHeight = 36;
static const CGFloat kSegmentGap = 4;

@implementation SGRFilterScroll {
    CAGradientLayer *_fade;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.showsHorizontalScrollIndicator = NO;
    self.showsVerticalScrollIndicator = NO;
    _fade = [CAGradientLayer layer];
    _fade.startPoint = CGPointMake(0, 0.5);
    _fade.endPoint = CGPointMake(1, 0.5);
    _fade.colors = @[(id)UIColor.clearColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.whiteColor.CGColor, (id)UIColor.clearColor.CGColor];
    _fade.locations = @[@0, @0.06, @0.94, @1];
    self.layer.mask = _fade;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fade.frame = self.bounds;
    [CATransaction commit];
}

@end

@interface SGRFilterSegment ()
@end

@implementation SGRFilterSegment

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.layer.cornerRadius = kSegmentHeight / 2;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _label = [UILabel new];
    _label.textAlignment = NSTextAlignmentCenter;
    _label.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryLarge);
    _label.userInteractionEnabled = NO;
    [self addSubview:_label];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _label.frame = self.bounds;
}

- (void)setSelected:(BOOL)selected {
    [super setSelected:selected];
    _label.textColor = selected ? SGRPrimary() : SGRSecondary();
    self.backgroundColor = selected ? [UIColor colorWithWhite:1 alpha:0.14] : UIColor.clearColor;
}

@end

@interface SGRFilterLens ()
@property (nonatomic, strong) UIView *pane;
@property (nonatomic, strong) SGRFilterScroll *scroll;
@property (nonatomic, strong) UIView *thumb;
@property (nonatomic, strong) NSMutableArray<SGRFilterSegment *> *segments;
@property (nonatomic, copy) NSString *signature;
@property (nonatomic) NSInteger selected;
@property (nonatomic) BOOL placed;
@end

@implementation SGRFilterLens

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _pane = [UIView new];
    _pane.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    _pane.layer.cornerRadius = kSegmentHeight / 2;
    _pane.layer.cornerCurve = kCACornerCurveContinuous;
    _pane.userInteractionEnabled = NO;
    [self addSubview:_pane];

    _thumb = [UIView new];
    _thumb.backgroundColor = [UIColor colorWithWhite:1 alpha:0.16];
    _thumb.layer.cornerRadius = kSegmentHeight / 2;
    _thumb.layer.cornerCurve = kCACornerCurveContinuous;
    _thumb.userInteractionEnabled = NO;
    [self addSubview:_thumb];

    _scroll = [SGRFilterScroll new];
    [self addSubview:_scroll];
    _segments = [NSMutableArray array];
    _selected = 0;
    return self;
}

- (void)setKinds:(NSArray<NSDictionary *> *)kinds selectedID:(NSString *)selectedID width:(CGFloat)width {
    NSString *signature = [NSString stringWithFormat:@"%lu|%@|%.0f", (unsigned long)kinds.count, selectedID ?: @"", width];
    if ([self.signature isEqualToString:signature]) return;
    self.signature = signature;
    for (SGRFilterSegment *segment in self.segments) [segment removeFromSuperview];
    [self.segments removeAllObjects];

    CGFloat x = 0;
    _selected = 0;
    for (NSUInteger i = 0; i < kinds.count; i++) {
        NSDictionary *kind = kinds[i];
        NSString *title = kind[@"title"] ?: kind[@"id"] ?: @"";
        SGRFilterSegment *segment = [[SGRFilterSegment alloc] initWithFrame:CGRectZero];
        segment.kindID = kind[@"id"];
        segment.label.text = title;
        CGSize size = [title sizeWithAttributes:@{NSFontAttributeName: segment.label.font}];
        CGFloat segmentWidth = ceil(size.width) + 24;
        segment.frame = CGRectMake(x, 0, segmentWidth, kSegmentHeight);
        [segment addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];
        [self.scroll addSubview:segment];
        [self.segments addObject:segment];
        if ([segment.kindID isEqualToString:selectedID]) _selected = (NSInteger)i;
        x += segmentWidth + kSegmentGap;
    }
    self.scroll.contentSize = CGSizeMake(x, kSegmentHeight);
    self.placed = NO;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.pane.frame = self.bounds;
    self.scroll.frame = CGRectInset(self.bounds, 2, 0);
    SGRFilterSegment *picked = self.segments.count ? self.segments[(NSUInteger)MIN((NSUInteger)MAX(0, self.selected), self.segments.count - 1)] : nil;
    if (!picked) {
        self.thumb.hidden = YES;
        return;
    }
    self.thumb.hidden = NO;
    CGRect frame = [self.scroll convertRect:picked.frame toView:self];
    if (self.placed && !CGRectEqualToRect(self.thumb.frame, frame)) {
        SGRAnimate(SGRMotionLayout, ^{
            self.thumb.frame = frame;
        }, nil);
    } else {
        self.thumb.frame = frame;
        self.placed = YES;
    }
    for (SGRFilterSegment *segment in self.segments) segment.selected = segment == picked;
}

- (void)pick:(SGRFilterSegment *)segment {
    NSUInteger index = [self.segments indexOfObjectIdenticalTo:segment];
    if (index == NSNotFound || (NSInteger)index == self.selected) return;
    self.selected = (NSInteger)index;
    [self setNeedsLayout];
    if (self.onPick) self.onPick(segment.kindID);
}

@end
