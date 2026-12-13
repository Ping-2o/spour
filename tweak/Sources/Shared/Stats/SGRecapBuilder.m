#import "SGRecapBuilder.h"
#import "SGRecap.h"
#import "SGRecapPeriod.h"
#import "SGRecapCount.h"
#import "SGStatsPlay.h"
#import "SGStatsItem.h"

@interface SGRecapBuilder () {
    NSArray<SGRecapPeriod *> *_periods;
    NSInteger _firstWeekday;
    NSMutableArray<SGStatsPlay *> *_plays;
    BOOL _finished;
}
@end

static int64_t dayOf(SGStatsPlay *play) {
    int64_t shifted = play.started + play.zone;
    return shifted >= 0 ? shifted / 86400 : (shifted - 86399) / 86400;
}

static SGRecapCount *countFor(NSMutableDictionary<NSString *, SGRecapCount *> *counts, NSString *key, NSString *name, SGStatsPlay *play) {
    SGRecapCount *count = counts[key];
    if (!count) {
        count = [SGRecapCount new];
        count.name = name;
        count.trackKey = [play.track hasPrefix:@"spotify:"] ? play.track : nil;
        counts[key] = count;
    }
    count.plays++;
    count.ms += play.listenedMs;
    return count;
}

static NSArray<SGStatsItem *> *itemsOf(NSDictionary<NSString *, SGRecapCount *> *counts) {
    NSArray<SGRecapCount *> *sorted = [counts.allValues sortedArrayUsingComparator:^NSComparisonResult(SGRecapCount *a, SGRecapCount *b) {
        if (a.plays != b.plays) return a.plays > b.plays ? NSOrderedAscending : NSOrderedDescending;
        if (a.ms != b.ms) return a.ms > b.ms ? NSOrderedAscending : NSOrderedDescending;
        return [a.name ?: @"" compare:b.name ?: @""];
    }];
    NSMutableArray<SGStatsItem *> *items = [NSMutableArray array];
    for (SGRecapCount *count in sorted) {
        if (items.count >= 50) break;
        SGStatsItem *item = [SGStatsItem new];
        item.key = count.trackKey ?: count.name;
        item.title = count.name;
        item.uri = count.trackKey;
        item.coverTrack = count.trackKey;
        item.plays = count.plays;
        item.ms = count.ms;
        [items addObject:item];
    }
    return items;
}

@implementation SGRecapBuilder

- (instancetype)initWithPeriods:(NSArray<SGRecapPeriod *> *)periods firstWeekday:(NSInteger)firstWeekday {
    if ((self = [super init])) {
        _periods = periods ?: @[];
        _firstWeekday = firstWeekday > 0 ? firstWeekday : 1;
        _plays = [NSMutableArray array];
    }
    return self;
}

- (void)addPlay:(SGStatsPlay *)play {
    if (play && !_finished) [_plays addObject:play];
}

- (void)finish {
    _finished = YES;
}

- (SGRecap *)recapOf:(SGRecapPeriod *)period {
    SGRecap *recap = [SGRecap new];
    recap.period = period;
    if (!period) return recap;

    NSMutableDictionary<NSString *, SGRecapCount *> *trackCounts = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, SGRecapCount *> *artistCounts = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, SGRecapCount *> *albumCounts = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, SGRecapCount *> *nightCounts = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, SGRecapCount *> *morningCounts = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSNumber *> *days = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSNumber *> *months = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSNumber *, NSNumber *> *years = [NSMutableDictionary dictionary];
    NSMutableArray<SGStatsPlay *> *inPeriod = [NSMutableArray array];
    int64_t hourMs[24] = {0};
    int64_t weekdayMs[7] = {0};
    NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
    SGRecapPeriod *previous = period.previous;

    for (SGStatsPlay *play in _plays) {
        int64_t day = dayOf(play);
        NSNumber *bucket = @(day);
        if (day >= previous.startDay && day < previous.endDay) {
            recap.previousMs += play.listenedMs;
            continue;
        }
        if (day < period.startDay || day >= period.endDay) continue;
        [inPeriod addObject:play];
        recap.ms += play.listenedMs;
        recap.plays++;
        if (play.kind == SGStatsKindMusic) recap.musicMs += play.listenedMs;
        else if (play.kind == SGStatsKindPodcast || play.kind == SGStatsKindAudiobook) recap.podcastMs += play.listenedMs;
        days[bucket] = @(days[bucket].longLongValue + play.listenedMs);

        int64_t hour = ((play.started + play.zone) % 86400) / 3600;
        hourMs[hour] += play.listenedMs;
        NSInteger sunday = (NSInteger)((day + 4) % 7);
        NSInteger weekday = (sunday - (_firstWeekday - 1) + 7) % 7;
        weekdayMs[weekday] += play.listenedMs;

        NSString *trackKey = play.track.length ? play.track : [NSString stringWithFormat:@"%@|%@", play.title ?: @"", play.artistName ?: @""];
        NSString *trackName = play.title ?: play.track;
        countFor(trackCounts, trackKey, trackName, play);
        if (hour < 6) countFor(nightCounts, trackKey, trackName, play);
        else if (hour < 12) countFor(morningCounts, trackKey, trackName, play);
        for (id entry in play.artists) {
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            NSDictionary *artist = entry;
            NSString *name = [artist[SGStatsArtistName] isKindOfClass:NSString.class] ? artist[SGStatsArtistName] : nil;
            if (!name.length) continue;
            NSString *uri = [artist[SGStatsArtistURI] isKindOfClass:NSString.class] ? artist[SGStatsArtistURI] : nil;
            countFor(artistCounts, uri ?: [@"name:" stringByAppendingString:name.lowercaseString], name, play);
        }
        if (play.album.length) {
            NSString *albumKey = play.albumURI.length ? play.albumURI : [NSString stringWithFormat:@"name:%@|%@", play.album.lowercaseString, (play.artistName ?: @"").lowercaseString];
            countFor(albumCounts, albumKey, play.album, play);
        }
        NSDate *date = [NSDate dateWithTimeIntervalSince1970:play.started];
        NSDateComponents *parts = [calendar components:NSCalendarUnitMonth | NSCalendarUnitYear fromDate:date];
        months[@(parts.month - 1)] = @(months[@(parts.month - 1)].longLongValue + play.listenedMs);
        years[@(parts.year)] = @(years[@(parts.year)].longLongValue + play.listenedMs);
    }

    recap.trackCount = trackCounts.count;
    recap.artistCount = artistCounts.count;
    recap.albumCount = albumCounts.count;
    recap.tracks = itemsOf(trackCounts);
    recap.artists = itemsOf(artistCounts);
    recap.albums = itemsOf(albumCounts);
    recap.onRepeat = recap.tracks.firstObject;

    NSMutableArray<NSNumber *> *hours = [NSMutableArray array];
    for (NSInteger i = 0; i < 24; i++) [hours addObject:@(hourMs[i])];
    recap.hours = hours;
    NSMutableArray<NSNumber *> *weekdays = [NSMutableArray array];
    for (NSInteger i = 0; i < 7; i++) [weekdays addObject:@(weekdayMs[i])];
    recap.weekdays = weekdays;

    int64_t topDay = 0, topDayMs = 0;
    for (NSNumber *day in days) {
        if (days[day].longLongValue > topDayMs) { topDayMs = days[day].longLongValue; topDay = day.longLongValue; }
    }
    recap.topDay = topDay;
    recap.topDayMs = topDayMs;
    recap.activeDays = days.count;

    // The longest run of days with music.
    int64_t best = 0, run = 0, last = INT64_MIN;
    for (NSNumber *day in [days.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        int64_t value = day.longLongValue;
        run = (last != INT64_MIN && value == last + 1) ? run + 1 : 1;
        last = value;
        if (run > best) best = run;
    }
    recap.bestStreak = best;

    // The longest session: plays no more than half an hour apart.
    [inPeriod sortUsingComparator:^NSComparisonResult(SGStatsPlay *a, SGStatsPlay *b) {
        return a.started < b.started ? NSOrderedAscending : a.started > b.started ? NSOrderedDescending : NSOrderedSame;
    }];
    int64_t sessionStart = 0, sessionEnd = 0, sessionMs = 0;
    for (SGStatsPlay *play in inPeriod) {
        int64_t end = play.started + play.listenedMs / 1000;
        if (!sessionStart || play.started - sessionEnd > 1800) {
            sessionStart = play.started;
            sessionMs = 0;
        }
        sessionEnd = MAX(sessionEnd, end);
        sessionMs += play.listenedMs;
        if (sessionMs > recap.sessionMs) {
            recap.sessionMs = sessionMs;
            recap.sessionStart = sessionStart;
            recap.sessionEnd = sessionEnd;
        }
    }

    recap.nightSong = itemsOf(nightCounts).firstObject;
    recap.morningSong = itemsOf(morningCounts).firstObject;
    recap.artistShare = recap.plays ? (double)recap.artists.firstObject.plays / (double)recap.plays : 0;
    recap.loyalty = recap.ms ? (double)recap.artists.firstObject.ms / (double)recap.ms : 0;
    NSInteger once = 0;
    for (SGStatsItem *track in recap.tracks) if (track.plays == 1) once++;
    recap.discoveryShare = recap.trackCount ? (double)once / (double)recap.trackCount : 0;
    recap.trackNew = recap.discoveryShare > 0.5;
    recap.trackRepeat = !recap.trackNew;
    recap.artistNew = recap.artistCount <= 3;
    int64_t weekend = 0;
    for (NSInteger i = 0; i < 7; i++) {
        NSInteger sunday = (i + (_firstWeekday - 1)) % 7;
        if (sunday == 0 || sunday == 6) weekend += weekdayMs[i];
    }
    recap.weekendShare = recap.ms ? (double)weekend / (double)recap.ms : 0;
    recap.periodsBefore = period ? (NSInteger)[_periods indexOfObject:period] : 0;
    if (recap.periodsBefore == NSNotFound) recap.periodsBefore = 0;

    NSMutableArray<NSNumber *> *monthly = [NSMutableArray array];
    for (NSInteger i = 0; i < 12; i++) [monthly addObject:@(months[@(i)].longLongValue)];
    recap.monthly = monthly;
    NSMutableArray<NSNumber *> *yearly = [NSMutableArray array];
    for (NSNumber *year in [years.allKeys sortedArrayUsingSelector:@selector(compare:)]) [yearly addObject:years[year]];
    recap.years = yearly;
    return recap;
}

@end
