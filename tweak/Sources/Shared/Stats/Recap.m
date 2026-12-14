#import "Core/SGPrefs.h"
#import "Recap.h"
#import "SGRecapPeriod.h"

NSNotificationName const SGRecapDueDidChangeNotification = @"spotifyglass.recapDueDidChange";

static int64_t dayOf(NSDate *date) {
    int64_t epoch = (int64_t)date.timeIntervalSince1970;
    int64_t zone = [NSTimeZone.localTimeZone secondsFromGMTForDate:date];
    int64_t shifted = epoch + zone;
    return shifted >= 0 ? shifted / 86400 : (shifted - 86399) / 86400;
}

SGRecapPeriod *SGRecapDuePeriod(void) {
    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSDate *weekStart = nil;
    NSTimeInterval length = 0;
    if (![calendar rangeOfUnit:NSCalendarUnitWeekOfYear startDate:&weekStart interval:&length forDate:NSDate.date]) return nil;
    int64_t end = dayOf(weekStart);
    return [SGRecapPeriod periodWithKind:SGRecapKindWeek startDay:end - 7 endDay:end partial:NO];
}

void SGRecapNoteDue(void) {
    SGMigrateKey(SGKeyRecapSeenWas, SGKeyRecapSeen);
    SGMigrateKey(SGKeyRecapAnnouncedWas, SGKeyRecapAnnounced);
    SGRecapPeriod *period = SGRecapDuePeriod();
    if (!period) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if ([[defaults stringForKey:SGKeyRecapAnnounced] isEqualToString:period.identifier]) return;
    [defaults setObject:period.identifier forKey:SGKeyRecapAnnounced];
    [NSNotificationCenter.defaultCenter postNotificationName:SGRecapDueDidChangeNotification object:period];
}

NSString *SGRecapDueTitle(SGRecapPeriod *period) {
    switch (period.kind) {
        case SGRecapKindWeek: return @"Weekly Recap is ready";
        case SGRecapKindMonth: return @"Monthly Recap is ready";
        default: return @"Yearly Recap is ready";
    }
}
