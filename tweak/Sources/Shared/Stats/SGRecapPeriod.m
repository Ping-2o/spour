#import "SGRecapPeriod.h"

@implementation SGRecapPeriod

+ (instancetype)periodWithKind:(SGRecapKind)kind startDay:(int64_t)startDay endDay:(int64_t)endDay partial:(BOOL)partial {
    SGRecapPeriod *period = [SGRecapPeriod new];
    period.kind = kind;
    period.startDay = startDay;
    period.endDay = endDay;
    period.partial = partial;
    return period;
}

- (NSString *)identifier {
    return [NSString stringWithFormat:@"%ld|%lld|%lld|%d", (long)self.kind, self.startDay, self.endDay, self.partial];
}

- (SGRecapPeriod *)previous {
    int64_t length = MAX((int64_t)1, self.endDay - self.startDay);
    return [SGRecapPeriod periodWithKind:self.kind startDay:self.startDay - length endDay:self.startDay partial:NO];
}

- (NSDate *)startDate {
    return [NSDate dateWithTimeIntervalSince1970:(NSTimeInterval)self.startDay * 86400];
}

- (NSString *)name {
    NSDateFormatter *format = [NSDateFormatter new];
    format.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    format.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
    format.dateFormat = self.kind == SGRecapKindWeek ? @"d MMM yyyy" : self.kind == SGRecapKindMonth ? @"MMMM yyyy" : @"yyyy";
    NSString *name = [format stringFromDate:self.startDate];
    return self.kind == SGRecapKindWeek ? [@"Week of " stringByAppendingString:name] : name;
}

- (id)copyWithZone:(NSZone *)zone {
    return [SGRecapPeriod periodWithKind:self.kind startDay:self.startDay endDay:self.endDay partial:self.partial];
}

- (BOOL)isEqual:(id)object {
    return [object isKindOfClass:SGRecapPeriod.class] && [[object identifier] isEqualToString:self.identifier];
}

- (NSUInteger)hash {
    return self.identifier.hash;
}

@end
