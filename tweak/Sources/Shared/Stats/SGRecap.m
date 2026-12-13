#import "SGRecap.h"
#import "SGRecapPeriod.h"

@implementation SGRecap

- (NSString *)title {
    return self.period.name ?: @"Your recap";
}

@end
