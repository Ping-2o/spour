// The custom views of the stats pages: the chart's bars, the hours clock, the month bars and the
// two-handled month strip, the period controls and the glass button they are made of.
#import <UIKit/UIKit.h>

@class SGStatsBucket;

@interface SGStatsGlassButton : UIButton
+ (instancetype)buttonWithSymbol:(NSString *)symbol label:(NSString *)label;
@end

@interface SGStatsControls : UIView
@property (nonatomic, readonly) UISegmentedControl *segments;
@property (nonatomic, readonly) SGStatsGlassButton *previous;
@property (nonatomic, readonly) SGStatsGlassButton *next;
@property (nonatomic, copy) NSString *range;
- (void)showRange:(NSString *)range field:(UIColor *)field;
@end

@interface SGStatsBarsView : UIView
@property (nonatomic, copy) NSArray<SGStatsBucket *> *buckets;
@property (nonatomic) NSInteger selected;
@property (nonatomic, copy) void (^picked)(NSInteger index);
+ (UIFont *)markFont;
@end

@interface SGStatsClockView : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *hours;
@end

@interface SGStatsMonthBars : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *months;
@property (nonatomic) NSInteger first;
@property (nonatomic) NSInteger count;
@property (nonatomic) NSInteger from;
@property (nonatomic) NSInteger to;
@end

@interface SGStatsMonthStrip : UIView
@property (nonatomic, readonly) NSInteger last;
@property (nonatomic, copy) void (^changed)(void);
- (void)showMonths:(NSArray<NSNumber *> *)months first:(NSInteger)first last:(NSInteger)last;
- (void)pickFrom:(NSInteger)from to:(NSInteger)to scroll:(BOOL)scroll;
- (NSInteger)monthAt:(CGFloat)x;
- (void)moveEdgeTo:(NSInteger)month start:(BOOL)start;
+ (CGFloat)height;
@end
