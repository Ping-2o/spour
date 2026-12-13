// A week, a month or a year of listening, by day index (days since 1970, in the listener's own
// zone, the same index the history buckets by). A period knows its name, its identifier and the
// period before it.
#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, SGRecapKind) {
    SGRecapKindWeek = 0,
    SGRecapKindMonth = 1,
    SGRecapKindYear = 2,
};

@interface SGRecapPeriod : NSObject <NSCopying>

@property (nonatomic) SGRecapKind kind;
@property (nonatomic) int64_t startDay;   // inclusive
@property (nonatomic) int64_t endDay;     // exclusive
@property (nonatomic) BOOL partial;      // the period is not over yet

+ (instancetype)periodWithKind:(SGRecapKind)kind startDay:(int64_t)startDay endDay:(int64_t)endDay partial:(BOOL)partial;

- (NSString *)identifier;
- (SGRecapPeriod *)previous;
- (NSString *)name;

@end
