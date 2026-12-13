#import "Stats.h"
#import "Core/SGPrefs.h"

NSNotificationName const SGStatsDidChangeNotification = @"spotifyglass.statsDidChange";
NSNotificationName const SGStatsWillClearNotification = @"spotifyglass.statsWillClear";
NSNotificationName const SGStatsTransferDidChangeNotification = @"spotifyglass.statsTransferDidChange";
NSNotificationName const SGStatsCoversDidChangeNotification = @"spotifyglass.statsCoversDidChange";

NSString *const SGStatsArtistURI = @"uri";
NSString *const SGStatsArtistName = @"name";

BOOL SGStatsKeeping(void) {
    return SGEnabled(SGKeyStats);
}

NSURL *SGStatsFolder(void) {
    NSURL *documents = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    return [documents URLByAppendingPathComponent:@"spoti.pw" isDirectory:YES];
}

SGStatsKind SGStatsKindOfURI(NSString *uri) {
    if ([uri hasPrefix:@"spotify:episode:"] || [uri hasPrefix:@"spotify:show:"]) return SGStatsKindPodcast;
    if ([uri hasPrefix:@"spotify:audiobook:"] || [uri hasPrefix:@"spotify:chapter:"]) return SGStatsKindAudiobook;
    if ([uri hasPrefix:@"spotify:track:"] || [uri hasPrefix:@"spotify:local:"]) return SGStatsKindMusic;
    return SGStatsKindOther;
}

SGStatsSpan SGStatsSpanForRange(SGStatsRange range, NSDate *anchor, int64_t firstPlay) {
    SGStatsSpan span = {0};
    if (range == SGStatsRangeAll) {
        int64_t start = firstPlay ?: (int64_t)anchor.timeIntervalSince1970;
        span.start = start;
        span.end = (int64_t)NSDate.date.timeIntervalSince1970;
        return span;
    }
    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    NSCalendarUnit unit = range == SGStatsRangeWeek ? NSCalendarUnitWeekOfYear
                       : range == SGStatsRangeMonth ? NSCalendarUnitMonth : NSCalendarUnitYear;
    NSDate *start = nil;
    NSTimeInterval length = 0;
    if (![calendar rangeOfUnit:unit startDate:&start interval:&length forDate:anchor ?: NSDate.date]) return span;
    NSDate *end = [start dateByAddingTimeInterval:length];
    NSDate *previousStart = [calendar dateByAddingUnit:unit value:-1 toDate:start options:0];
    span.start = (int64_t)start.timeIntervalSince1970;
    span.end = (int64_t)end.timeIntervalSince1970;
    span.previousStart = (int64_t)previousStart.timeIntervalSince1970;
    span.previousEnd = span.start;
    return span;
}

NSString *SGStatsRangeName(SGStatsRange range) {
    switch (range) {
        case SGStatsRangeWeek: return @"Week";
        case SGStatsRangeMonth: return @"Month";
        case SGStatsRangeYear: return @"Year";
        default: return @"All time";
    }
}

NSString *SGStatsDurationText(int64_t ms, BOOL minutes) {
    int64_t total = MAX((int64_t)0, ms) / 60000;
    if (minutes) {
        if (total < 60) return [NSString stringWithFormat:@"%lld min", total];
        int64_t hours = total / 60;
        int64_t rest = total % 60;
        return rest ? [NSString stringWithFormat:@"%lld h %lld min", hours, rest] : [NSString stringWithFormat:@"%lld h", hours];
    }
    int64_t hours = total / 60;
    int64_t rest = total % 60;
    return rest ? [NSString stringWithFormat:@"%lld h %lld min", hours, rest] : [NSString stringWithFormat:@"%lld h", hours];
}
