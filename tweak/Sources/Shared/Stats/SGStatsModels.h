// The small models the stats page and its charts pass around: what an earlier period held, one bar
// of a chart, and the context a chart page is opened with.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "Shared/Stats/Stats.h"

@class SGStatsBefore;

@interface SGStatsBefore : NSObject
@property (nonatomic) NSInteger kind;
@property (nonatomic, copy) NSString *name;
@property (nonatomic) NSInteger months;
@end

@interface SGStatsBucket : NSObject
@property (nonatomic) int64_t ms;
@property (nonatomic) BOOL future;
@property (nonatomic) BOOL current;
@property (nonatomic, copy) NSString *mark;
@property (nonatomic, copy) NSString *name;
@end

@interface SGStatsChartContext : NSObject
@property (nonatomic) NSInteger group;
@property (nonatomic) SGStatsSpan span;
@property (nonatomic, copy) NSString *earlier;
@property (nonatomic, copy) NSString *caption;
@property (nonatomic, strong) SGStatsBefore *before;
@property (nonatomic) NSInteger runUnit;
@property (nonatomic, strong) UIColor *field;
@end
