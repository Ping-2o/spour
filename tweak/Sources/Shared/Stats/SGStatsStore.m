#import "SGStatsStore.h"
#import "SGStatsPlay.h"
#import "SGStatsItem.h"
#import "SGStatsSummary.h"
#import "SGStatsChart.h"
#import "SGStatsTally.h"
#import "SGStatsDocument.h"
#import "Core/SGLog.h"
#import <sqlite3.h>

// The schema and every query below are the ones the Chroma dylib runs (see the port note): plays is
// one row per counted play, play_artists one row per credited artist of it, and source 0 is a play
// heard on this iPhone while 1 is an import. user_version 2 is the import key.

static NSString *const kDatabase = @"Stats/history.sqlite";

static NSString *sg_text(sqlite3_stmt *statement, int column) {
    const unsigned char *text = sqlite3_column_text(statement, column);
    return text ? [NSString stringWithUTF8String:(const char *)text] : nil;
}

static void sg_bind(sqlite3_stmt *statement, int index, NSString *value) {
    if (value) sqlite3_bind_text(statement, index, value.UTF8String, -1, SQLITE_TRANSIENT);
    else sqlite3_bind_null(statement, index);
}

static BOOL sg_exec(sqlite3 *database, NSString *sql) {
    char *message = NULL;
    if (sqlite3_exec(database, sql.UTF8String, NULL, NULL, &message) == SQLITE_OK) return YES;
    SGLog(@"stats: %@ failed: %s", sql, message);
    if (message) sqlite3_free(message);
    return NO;
}

static sqlite3_stmt *sg_prepare(sqlite3 *database, NSString *sql) {
    sqlite3_stmt *statement = NULL;
    if (sqlite3_prepare_v2(database, sql.UTF8String, -1, &statement, NULL) != SQLITE_OK) {
        SGLog(@"stats: %@ would not prepare: %s", sql, sqlite3_errmsg(database));
        return NULL;
    }
    return statement;
}

static int64_t sg_scalar(sqlite3 *database, NSString *sql, int64_t fallback) {
    sqlite3_stmt *statement = sg_prepare(database, sql);
    if (!statement) return fallback;
    int64_t value = sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int64(statement, 0) : fallback;
    sqlite3_finalize(statement);
    return value;
}

// A play's own day index, the way the queries bucket them: (started + zone) / 86400.
static int64_t sg_dayOf(int64_t epoch, int64_t zone) {
    int64_t shifted = epoch + zone;
    return shifted >= 0 ? shifted / 86400 : (shifted - 86399) / 86400;
}

static int64_t sg_now(void) {
    return (int64_t)NSDate.date.timeIntervalSince1970;
}

static void sg_note(NSNotificationName name) {
    void (^post)(void) = ^{ [NSNotificationCenter.defaultCenter postNotificationName:name object:nil]; };
    if (NSThread.isMainThread) post();
    else dispatch_async(dispatch_get_main_queue(), post);
}

// The token pages observe in the defaults, so a change reaches them even when a page missed the
// notification.
static void sg_touch(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    [defaults setInteger:[defaults integerForKey:SGKeyStatsHistory] + 1 forKey:SGKeyStatsHistory];
}

@interface SGStatsStore () {
    sqlite3 *_database;
    NSURL *_file;
    BOOL _importing;
}
@end

@implementation SGStatsStore

+ (instancetype)shared {
    static SGStatsStore *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGStatsStore new]; });
    return shared;
}

#pragma mark - The file

- (BOOL)open {
    @synchronized (self) {
        if (_database) return YES;
        NSURL *file = [[SGStatsFolder() URLByAppendingPathComponent:@"Stats" isDirectory:YES] URLByAppendingPathComponent:@"history.sqlite"];
        [NSFileManager.defaultManager createDirectoryAtURL:file.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
        sqlite3 *database = NULL;
        if (sqlite3_open_v2(file.fileSystemRepresentation, &database,
                           SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, NULL) != SQLITE_OK) {
            if (database) sqlite3_close(database);
            return NO;
        }
        _database = database;
        _file = file;
        sg_exec(database, @"PRAGMA journal_mode=WAL");
        sg_exec(database, @"PRAGMA synchronous=NORMAL");
        [self migrateLocked];
        return YES;
    }
}

- (void)close {
    @synchronized (self) {
        if (!_database) return;
        sqlite3_close(_database);
        _database = NULL;
        _file = nil;
    }
}

- (BOOL)column:(NSString *)column existsIn:(NSString *)table {
    sqlite3_stmt *statement = sg_prepare(_database, [NSString stringWithFormat:@"PRAGMA table_info(%@)", table]);
    if (!statement) return NO;
    BOOL found = NO;
    while (sqlite3_step(statement) == SQLITE_ROW) {
        NSString *name = sg_text(statement, 1);
        if ([name isEqualToString:column]) { found = YES; break; }
    }
    sqlite3_finalize(statement);
    return found;
}

- (void)migrateLocked {
    int version = (int)sg_scalar(_database, @"PRAGMA user_version", 0);
    if (version < 1) {
        sg_exec(_database, @"CREATE TABLE IF NOT EXISTS plays (id INTEGER PRIMARY KEY, started INTEGER NOT NULL, zone INTEGER NOT NULL, ms INTEGER NOT NULL, duration INTEGER NOT NULL, track TEXT NOT NULL, title TEXT, artist TEXT, artists TEXT, album TEXT, album_uri TEXT, artwork TEXT, context TEXT, local INTEGER NOT NULL, kind INTEGER NOT NULL)");
        sg_exec(_database, @"CREATE TABLE IF NOT EXISTS play_artists (play INTEGER NOT NULL, position INTEGER NOT NULL, uri TEXT, name TEXT NOT NULL, PRIMARY KEY (play, position))");
        sg_exec(_database, @"CREATE INDEX IF NOT EXISTS plays_started ON plays(started)");
        sg_exec(_database, @"CREATE INDEX IF NOT EXISTS plays_track_started ON plays(track, started)");
        sg_exec(_database, @"DROP INDEX IF EXISTS plays_track");
        sg_exec(_database, @"PRAGMA user_version=1");
        version = 1;
    }
    if (version < 2) {
        if (![self column:@"source" existsIn:@"plays"]) sg_exec(_database, @"ALTER TABLE plays ADD COLUMN source INTEGER NOT NULL DEFAULT 0");
        if (![self column:@"import_key" existsIn:@"plays"]) sg_exec(_database, @"ALTER TABLE plays ADD COLUMN import_key TEXT");
        sg_exec(_database, @"CREATE UNIQUE INDEX IF NOT EXISTS plays_import_key ON plays(import_key)");
        sg_exec(_database, @"PRAGMA user_version=2");
    }
    sg_exec(_database, @"CREATE INDEX IF NOT EXISTS plays_album_unfilled ON plays(album, artist) WHERE album_uri IS NULL");
    sg_exec(_database, @"CREATE INDEX IF NOT EXISTS play_artists_unfilled ON play_artists(name) WHERE uri IS NULL");
}

- (int64_t)count {
    @synchronized (self) {
        if (![self open]) return 0;
        return sg_scalar(_database, @"SELECT COUNT(*) FROM plays", 0);
    }
}

- (int64_t)firstPlay {
    @synchronized (self) {
        if (![self open]) return 0;
        return sg_scalar(_database, @"SELECT MIN(started) FROM plays", 0);
    }
}

- (BOOL)isEmpty {
    return [self count] == 0;
}

- (void)clear {
    // Before the rows go, so a page can stop reading them.
    [NSNotificationCenter.defaultCenter postNotificationName:SGStatsWillClearNotification object:nil];
    @synchronized (self) {
        if (![self open]) return;
        sg_exec(_database, @"BEGIN");
        if (sg_exec(_database, @"DELETE FROM play_artists") && sg_exec(_database, @"DELETE FROM plays")) {
            sg_exec(_database, @"COMMIT");
            sg_exec(_database, @"VACUUM");
            sg_touch();
        } else {
            sg_exec(_database, @"ROLLBACK");
        }
    }
    sg_note(SGStatsDidChangeNotification);
}

#pragma mark - Writing a play

- (void)insertArtistsLocked:(SGStatsPlay *)play row:(int64_t)row {
    if (!play.artists.count) return;
    sqlite3_stmt *statement = sg_prepare(_database, @"INSERT INTO play_artists (play, position, uri, name) VALUES (?1, ?2, ?3, ?4)");
    if (!statement) return;
    NSInteger position = 0;
    for (id entry in play.artists) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        NSDictionary *artist = entry;
        NSString *name = artist[SGStatsArtistName];
        if (![name isKindOfClass:NSString.class] || !name.length) continue;
        sqlite3_reset(statement);
        sqlite3_bind_int64(statement, 1, row);
        sqlite3_bind_int64(statement, 2, position++);
        sg_bind(statement, 3, [artist[SGStatsArtistURI] isKindOfClass:NSString.class] ? artist[SGStatsArtistURI] : nil);
        sg_bind(statement, 4, name);
        sqlite3_step(statement);
    }
    sqlite3_finalize(statement);
}

- (void)updatePlayLocked:(SGStatsPlay *)play {
    if (play.row <= 0) return;
    sqlite3_stmt *statement = sg_prepare(_database, @"UPDATE plays SET ms = MAX(ms, ?1) WHERE id = ?2");
    if (!statement) return;
    sqlite3_bind_int64(statement, 1, MAX(play.listenedMs, play.storedMs));
    sqlite3_bind_int64(statement, 2, play.row);
    sqlite3_step(statement);
    sqlite3_finalize(statement);
}

- (int64_t)writePlay:(SGStatsPlay *)play {
    if (!play || ![play qualifies]) return 0;
    @synchronized (self) {
        if (![self open]) return 0;
        if (play.row > 0) {
            [self updatePlayLocked:play];
            play.written = YES;
            if (!_importing) {
                sg_touch();
                sg_note(SGStatsDidChangeNotification);
            }
            return play.row;
        }
        sqlite3_stmt *statement = sg_prepare(_database, @"INSERT OR IGNORE INTO plays (started, zone, ms, duration, track, title, artist, artists, album, album_uri, artwork, context, local, kind, source, import_key) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11, ?12, ?13, ?14, ?15, ?16)");
        if (!statement) return 0;
        sqlite3_bind_int64(statement, 1, play.started);
        sqlite3_bind_int64(statement, 2, play.zone);
        sqlite3_bind_int64(statement, 3, play.listenedMs);
        sqlite3_bind_int64(statement, 4, play.durationMs);
        sg_bind(statement, 5, play.track ?: @"");
        sg_bind(statement, 6, play.title);
        sg_bind(statement, 7, play.artistName);
        sg_bind(statement, 8, play.artistsJSON);
        sg_bind(statement, 9, play.album);
        sg_bind(statement, 10, play.albumURI);
        sg_bind(statement, 11, play.artwork);
        sg_bind(statement, 12, play.context);
        sqlite3_bind_int(statement, 13, play.local);
        sqlite3_bind_int64(statement, 14, play.kind);
        sqlite3_bind_int64(statement, 15, play.source);
        sg_bind(statement, 16, play.importKey);
        int result = sqlite3_step(statement);
        sqlite3_finalize(statement);
        if (result != SQLITE_DONE || sqlite3_changes(_database) == 0) {
            play.written = NO;
            return 0;
        }
        play.row = sqlite3_last_insert_rowid(_database);
        play.written = YES;
        play.counted = YES;
        [self insertArtistsLocked:play row:play.row];
        if (!_importing) {
            sg_touch();
            sg_note(SGStatsDidChangeNotification);
        }
        return play.row;
    }
}

- (void)updatePlay:(SGStatsPlay *)play {
    if (!play || play.row <= 0) return;
    @synchronized (self) {
        if (![self open]) return;
        [self updatePlayLocked:play];
        sg_touch();
        sg_note(SGStatsDidChangeNotification);
    }
}

- (int64_t)rowForTrack:(NSString *)track started:(int64_t)started within:(int64_t)window {
    if (!track.length) return 0;
    @synchronized (self) {
        if (![self open]) return 0;
        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT id FROM plays WHERE track = ?1 AND source = 0 AND started BETWEEN ?2 AND ?3 ORDER BY started DESC LIMIT 1");
        if (!statement) return 0;
        sg_bind(statement, 1, track);
        sqlite3_bind_int64(statement, 2, started - window);
        sqlite3_bind_int64(statement, 3, started + window);
        int64_t row = sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int64(statement, 0) : 0;
        sqlite3_finalize(statement);
        return row;
    }
}

- (int64_t)msOfRow:(int64_t)row {
    if (row <= 0) return 0;
    @synchronized (self) {
        if (![self open]) return 0;
        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT ms FROM plays WHERE id = ?1");
        if (!statement) return 0;
        sqlite3_bind_int64(statement, 1, row);
        int64_t ms = sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int64(statement, 0) : 0;
        sqlite3_finalize(statement);
        return ms;
    }
}

#pragma mark - Reading

- (int64_t)musicMsFrom:(int64_t)from to:(int64_t)to {
    @synchronized (self) {
        if (![self open]) return 0;
        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT COALESCE(SUM(ms), 0) FROM plays WHERE kind = 0 AND started >= ?1 AND started < ?2");
        if (!statement) return 0;
        sqlite3_bind_int64(statement, 1, from);
        sqlite3_bind_int64(statement, 2, to);
        int64_t value = sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int64(statement, 0) : 0;
        sqlite3_finalize(statement);
        return value;
    }
}

- (NSArray<NSNumber *> *)hoursFrom:(int64_t)from to:(int64_t)to {
    NSMutableArray<NSNumber *> *hours = [NSMutableArray array];
    for (NSInteger i = 0; i < 24; i++) [hours addObject:@0];
    @synchronized (self) {
        if (![self open]) return hours;
        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT ((started + zone) % 86400) / 3600 AS h, SUM(ms) FROM plays WHERE started >= ?1 AND started < ?2 GROUP BY h");
        if (!statement) return hours;
        sqlite3_bind_int64(statement, 1, from);
        sqlite3_bind_int64(statement, 2, to);
        while (sqlite3_step(statement) == SQLITE_ROW) {
            int64_t hour = sqlite3_column_int64(statement, 0);
            if (hour >= 0 && hour < 24) hours[(NSUInteger)hour] = @(sqlite3_column_int64(statement, 1));
        }
        sqlite3_finalize(statement);
    }
    return hours;
}

- (NSDictionary<NSNumber *, NSNumber *> *)daysFrom:(int64_t)from to:(int64_t)to {
    NSMutableDictionary<NSNumber *, NSNumber *> *days = [NSMutableDictionary dictionary];
    @synchronized (self) {
        if (![self open]) return days;
        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT (started + zone) / 86400 AS d, SUM(ms) FROM plays WHERE started >= ?1 AND started < ?2 GROUP BY d");
        if (!statement) return days;
        sqlite3_bind_int64(statement, 1, from);
        sqlite3_bind_int64(statement, 2, to);
        while (sqlite3_step(statement) == SQLITE_ROW) {
            days[@(sqlite3_column_int64(statement, 0))] = @(sqlite3_column_int64(statement, 1));
        }
        sqlite3_finalize(statement);
    }
    return days;
}

- (NSArray<NSNumber *> *)distinctDays {
    NSMutableArray<NSNumber *> *days = [NSMutableArray array];
    @synchronized (self) {
        if (![self open]) return days;
        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT DISTINCT (started + zone) / 86400 AS d FROM plays ORDER BY d");
        if (!statement) return days;
        while (sqlite3_step(statement) == SQLITE_ROW) [days addObject:@(sqlite3_column_int64(statement, 0))];
        sqlite3_finalize(statement);
    }
    return days;
}

- (NSArray<SGStatsPlay *> *)playsFrom:(int64_t)from to:(int64_t)to {
    NSMutableArray<SGStatsPlay *> *plays = [NSMutableArray array];
    @synchronized (self) {
        if (![self open]) return plays;
        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT id, started, zone, ms, duration, track, title, artist, artists, album, album_uri, artwork, context, local, kind, source, import_key FROM plays WHERE started >= ?1 AND started < ?2 ORDER BY started, id");
        if (!statement) return plays;
        sqlite3_bind_int64(statement, 1, from);
        sqlite3_bind_int64(statement, 2, to);
        while (sqlite3_step(statement) == SQLITE_ROW) {
            SGStatsPlay *play = [SGStatsPlay new];
            play.row = sqlite3_column_int64(statement, 0);
            play.started = sqlite3_column_int64(statement, 1);
            play.zone = sqlite3_column_int64(statement, 2);
            play.listenedMs = sqlite3_column_int64(statement, 3);
            play.durationMs = sqlite3_column_int64(statement, 4);
            play.track = sg_text(statement, 5);
            play.title = sg_text(statement, 6);
            play.album = sg_text(statement, 9);
            play.albumURI = sg_text(statement, 10);
            play.artwork = sg_text(statement, 11);
            play.context = sg_text(statement, 12);
            play.local = sqlite3_column_int(statement, 13) != 0;
            play.kind = sqlite3_column_int64(statement, 14);
            play.source = sqlite3_column_int64(statement, 15);
            play.importKey = sg_text(statement, 16);
            NSData *artists = [sg_text(statement, 8) dataUsingEncoding:NSUTF8StringEncoding];
            if (artists) play.artists = [NSJSONSerialization JSONObjectWithData:artists options:0 error:nil];
            [plays addObject:play];
        }
        sqlite3_finalize(statement);
    }
    return plays;
}

- (NSDictionary<NSNumber *, NSNumber *> *)months {    NSMutableDictionary<NSNumber *, NSNumber *> *months = [NSMutableDictionary dictionary];
    @synchronized (self) {
        if (![self open]) return months;
        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT CAST(strftime('%Y', started + zone, 'unixepoch') AS INTEGER) * 12 + CAST(strftime('%m', started + zone, 'unixepoch') AS INTEGER) - 1 AS m, SUM(ms) FROM plays GROUP BY m");
        if (!statement) return months;
        while (sqlite3_step(statement) == SQLITE_ROW) {
            months[@(sqlite3_column_int64(statement, 0))] = @(sqlite3_column_int64(statement, 1));
        }
        sqlite3_finalize(statement);
    }
    return months;
}

- (NSString *)topSQLFor:(SGStatsGroup)group {
    switch (group) {
        case SGStatsGroupArtists:
            return @"SELECT CASE WHEN a.uri IS NULL OR a.uri = '' THEN 'name:' || lower(a.name) ELSE a.uri END AS k, MAX(p.started), a.uri, a.name, NULL, p.artwork, p.local, COUNT(*) AS n, SUM(p.ms) AS t FROM play_artists a JOIN plays p ON p.id = a.play WHERE p.kind = 0 AND a.name <> '' AND p.started >= ?1 AND p.started < ?2 GROUP BY k ORDER BY n DESC, t DESC LIMIT ?3";
        case SGStatsGroupAlbums:
            return @"SELECT CASE WHEN p.album_uri IS NULL OR p.album_uri = '' THEN 'name:' || lower(p.album) || '|' || lower(COALESCE(p.artist, '')) ELSE p.album_uri END AS k, MAX(p.started), p.album_uri, p.album, p.artist, p.artwork, p.local, COUNT(*) AS n, SUM(p.ms) AS t FROM plays p WHERE p.kind = 0 AND p.album IS NOT NULL AND p.album <> '' AND p.started >= ?1 AND p.started < ?2 GROUP BY k ORDER BY n DESC, t DESC LIMIT ?3";
        default:
            return @"SELECT p.track AS k, MAX(p.started), p.track, p.title, p.artists, p.artwork, p.local, COUNT(*) AS n, SUM(p.ms) AS t FROM plays p WHERE p.kind = 0 AND p.started >= ?1 AND p.started < ?2 GROUP BY k ORDER BY n DESC, t DESC LIMIT ?3";
    }
}

- (NSArray<SGStatsItem *> *)top:(SGStatsGroup)group from:(int64_t)from to:(int64_t)to limit:(NSInteger)limit {
    NSMutableArray<SGStatsItem *> *items = [NSMutableArray array];
    @synchronized (self) {
        if (![self open]) return items;
        sqlite3_stmt *statement = sg_prepare(_database, [self topSQLFor:group]);
        if (!statement) return items;
        sqlite3_bind_int64(statement, 1, from);
        sqlite3_bind_int64(statement, 2, to);
        sqlite3_bind_int64(statement, 3, limit > 0 ? limit : 50);
        while (sqlite3_step(statement) == SQLITE_ROW) {
            SGStatsItem *item = [SGStatsItem new];
            item.key = sg_text(statement, 0);
            item.uri = sg_text(statement, 2);
            item.title = sg_text(statement, 3);
            item.subtitle = sg_text(statement, 4);
            item.artwork = sg_text(statement, 5);
            item.local = sqlite3_column_int(statement, 6) != 0;
            item.plays = sqlite3_column_int64(statement, 7);
            item.ms = sqlite3_column_int64(statement, 8);
            if (group == SGStatsGroupTracks) item.coverTrack = item.uri ?: item.key;
            if (!item.title.length) item.title = item.subtitle ?: item.key;
            [items addObject:item];
        }
        sqlite3_finalize(statement);
    }
    return items;
}

- (int64_t)distinctCount:(SGStatsGroup)group from:(int64_t)from to:(int64_t)to {
    NSString *sql;
    switch (group) {
        case SGStatsGroupArtists:
            sql = @"SELECT COUNT(DISTINCT CASE WHEN a.uri IS NULL OR a.uri = '' THEN 'name:' || lower(a.name) ELSE a.uri END) FROM play_artists a JOIN plays p ON p.id = a.play WHERE p.kind = 0 AND a.name <> '' AND p.started >= ?1 AND p.started < ?2";
            break;
        case SGStatsGroupAlbums:
            sql = @"SELECT COUNT(DISTINCT CASE WHEN p.album_uri IS NULL OR p.album_uri = '' THEN 'name:' || lower(p.album) || '|' || lower(COALESCE(p.artist, '')) ELSE p.album_uri END) FROM plays p WHERE p.kind = 0 AND p.album IS NOT NULL AND p.album <> '' AND p.started >= ?1 AND p.started < ?2";
            break;
        default:
            sql = @"SELECT COUNT(DISTINCT p.track) FROM plays p WHERE p.kind = 0 AND p.started >= ?1 AND p.started < ?2";
            break;
    }
    @synchronized (self) {
        if (![self open]) return 0;
        sqlite3_stmt *statement = sg_prepare(_database, sql);
        if (!statement) return 0;
        sqlite3_bind_int64(statement, 1, from);
        sqlite3_bind_int64(statement, 2, to);
        int64_t value = sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int64(statement, 0) : 0;
        sqlite3_finalize(statement);
        return value;
    }
}

- (int64_t)newCount:(SGStatsGroup)group from:(int64_t)from to:(int64_t)to {
    NSString *sql;
    switch (group) {
        case SGStatsGroupArtists:
            sql = @"SELECT COUNT(*) FROM (SELECT MIN(p.started) AS f FROM play_artists a JOIN plays p ON p.id = a.play WHERE p.kind = 0 AND a.name <> '' GROUP BY CASE WHEN a.uri IS NULL OR a.uri = '' THEN 'name:' || lower(a.name) ELSE a.uri END) WHERE f >= ?1 AND f < ?2";
            break;
        case SGStatsGroupAlbums:
            sql = @"SELECT COUNT(*) FROM (SELECT MIN(p.started) AS f FROM plays p WHERE p.kind = 0 AND p.album IS NOT NULL AND p.album <> '' GROUP BY CASE WHEN p.album_uri IS NULL OR p.album_uri = '' THEN 'name:' || lower(p.album) || '|' || lower(COALESCE(p.artist, '')) ELSE p.album_uri END) WHERE f >= ?1 AND f < ?2";
            break;
        default:
            sql = @"SELECT COUNT(*) FROM (SELECT MIN(p.started) AS f FROM plays p WHERE p.kind = 0 GROUP BY p.track) WHERE f >= ?1 AND f < ?2";
            break;
    }
    @synchronized (self) {
        if (![self open]) return 0;
        sqlite3_stmt *statement = sg_prepare(_database, sql);
        if (!statement) return 0;
        sqlite3_bind_int64(statement, 1, from);
        sqlite3_bind_int64(statement, 2, to);
        int64_t value = sqlite3_step(statement) == SQLITE_ROW ? sqlite3_column_int64(statement, 0) : 0;
        sqlite3_finalize(statement);
        return value;
    }
}

- (SGStatsChart *)chartForGroup:(SGStatsGroup)group span:(SGStatsSpan)span {
    SGStatsChart *chart = [SGStatsChart new];
    chart.group = group;
    chart.items = [self top:group from:span.start to:span.end limit:50];
    chart.count = [self distinctCount:group from:span.start to:span.end];
    chart.previousCount = [self distinctCount:group from:span.previousStart to:span.previousEnd];
    chart.musicMs = [self musicMsFrom:span.start to:span.end];
    chart.compared = span.previousEnd > span.previousStart && chart.previousCount > 0;

    NSMutableDictionary<NSString *, NSNumber *> *places = [NSMutableDictionary dictionary];
    if (chart.compared) {
        NSInteger place = 1;
        for (SGStatsItem *item in [self top:group from:span.previousStart to:span.previousEnd limit:50]) {
            if (item.key) places[item.key] = @(place);
            place++;
        }
    }
    NSInteger found = 0;
    for (SGStatsItem *item in chart.items) {
        item.previousPlace = (chart.compared && item.key) ? places[item.key].integerValue : 0;
        if (item.artwork.length) found++;
    }
    chart.foundCount = found;
    return chart;
}

- (SGStatsSummary *)summaryFrom:(int64_t)from to:(int64_t)to range:(SGStatsRange)range {
    SGStatsSummary *summary = [SGStatsSummary new];
    summary.range = range;
    summary.rangeStart = [NSDate dateWithTimeIntervalSince1970:from];
    int64_t length = MAX((int64_t)0, to - from);
    summary.span = (SGStatsSpan){ from, to, from - length, from };

    @synchronized (self) {
        if (![self open]) return summary;
        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT COUNT(*), COALESCE(SUM(ms), 0) FROM plays WHERE started >= ?1 AND started < ?2");
        if (statement) {
            sqlite3_bind_int64(statement, 1, from);
            sqlite3_bind_int64(statement, 2, to);
            if (sqlite3_step(statement) == SQLITE_ROW) {
                summary.plays = sqlite3_column_int64(statement, 0);
                summary.ms = sqlite3_column_int64(statement, 1);
            }
            sqlite3_finalize(statement);
        }
        summary.previousMs = sg_scalar(_database, [NSString stringWithFormat:@"SELECT COALESCE(SUM(ms), 0) FROM plays WHERE started >= %lld AND started < %lld", summary.span.previousStart, summary.span.previousEnd], 0);
        int64_t first = sg_scalar(_database, @"SELECT MIN(started) FROM plays", 0);
        if (first) summary.firstPlay = [NSDate dateWithTimeIntervalSince1970:first];
    }

    summary.tracks = [self top:SGStatsGroupTracks from:from to:to limit:5];
    summary.artists = [self top:SGStatsGroupArtists from:from to:to limit:5];
    summary.albums = [self top:SGStatsGroupAlbums from:from to:to limit:5];
    summary.hours = [self hoursFrom:from to:to];
    summary.days = [self daysFrom:from to:to];

    // Streaks over every day with a play: the longest run, and the run that reaches today (or
    // yesterday, while today is still empty).
    NSArray<NSNumber *> *days = [self distinctDays];
    int64_t best = 0;
    int64_t run = 0;
    int64_t last = INT64_MIN;
    for (NSNumber *day in days) {
        int64_t value = day.longLongValue;
        run = (last != INT64_MIN && value == last + 1) ? run + 1 : 1;
        last = value;
        if (run > best) best = run;
    }
    int64_t today = sg_dayOf(sg_now(), [NSTimeZone.localTimeZone secondsFromGMTForDate:NSDate.date]);
    summary.bestStreak = best;
    summary.currentStreak = (last == today || last == today - 1) ? run : 0;
    return summary;
}

#pragma mark - Import

static NSString *sg_string(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static int64_t sg_integer(id value) {
    if ([value isKindOfClass:NSNumber.class]) return [(NSNumber *)value longLongValue];
    if ([value isKindOfClass:NSString.class]) return [(NSString *)value longLongValue];
    return 0;
}

static int64_t sg_epochOf(id value, BOOL *local) {
    NSString *text = sg_string(value);
    if (!text.length) return 0;
    static NSDateFormatter *utc, *zone;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        utc = [NSDateFormatter new];
        utc.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        utc.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:0];
        utc.dateFormat = @"yyyy-MM-dd'T'HH:mm:ss";
        zone = [NSDateFormatter new];
        zone.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
        zone.dateFormat = @"yyyy-MM-dd HH:mm";
    });
    NSString *trimmed = text.length > 19 ? [text substringToIndex:19] : text;
    NSDate *date = [utc dateFromString:trimmed];
    if (date) { if (local) *local = NO; return (int64_t)date.timeIntervalSince1970; }
    date = [zone dateFromString:text];
    if (date) { if (local) *local = YES; return (int64_t)date.timeIntervalSince1970; }
    return 0;
}

- (NSString *)importKeyFor:(SGStatsPlay *)play
{
    if (play.importKey.length) return play.importKey;
    if (!play.track.length) return [NSString stringWithFormat:@"n|%lld|%lld", play.started, play.listenedMs];
    if (play.kind == SGStatsKindPodcast) return [NSString stringWithFormat:@"x|%@|%lld|%lld", play.track, play.started, play.listenedMs];
    if (play.kind == SGStatsKindAudiobook) return [NSString stringWithFormat:@"a|%@|%lld|%lld", play.track, play.started, play.listenedMs];
    return [NSString stringWithFormat:@"r|%@|%lld", play.track, play.started];
}

- (void)importEntry:(NSDictionary *)entry tally:(SGStatsTally *)tally {
    SGStatsPlay *play = [SGStatsPlay new];
    int64_t ms = sg_integer(entry[@"ms_played"]) ?: sg_integer(entry[@"msPlayed"]) ?: sg_integer(entry[@"ms"]);
    if (ms <= 0) {
        play.discarded = YES;
        [tally add:play];
        return;
    }
    int64_t started = sg_integer(entry[@"started"]);
    BOOL localEnd = NO;
    if (!started) {
        int64_t end = sg_epochOf(entry[@"ts"], &localEnd);
        if (!end) end = sg_epochOf(entry[@"endTime"], &localEnd);
        started = end ? end - ms / 1000 : 0;
    }
    if (started <= 0) {
        play.discarded = YES;
        [tally add:play];
        return;
    }

    NSString *trackURI = sg_string(entry[@"spotify_track_uri"]);
    NSString *episodeURI = sg_string(entry[@"spotify_episode_uri"]);
    NSString *audiobookURI = sg_string(entry[@"audiobook_chapter_uri"]) ?: sg_string(entry[@"audiobook_uri"]);
    NSString *title = sg_string(entry[@"title"]) ?: sg_string(entry[@"master_metadata_track_name"]) ?: sg_string(entry[@"episode_name"]) ?: sg_string(entry[@"audiobook_chapter_title"]) ?: sg_string(entry[@"trackName"]);
    NSString *artist = sg_string(entry[@"master_metadata_album_artist_name"]) ?: sg_string(entry[@"artistName"]) ?: sg_string(entry[@"episode_show_name"]) ?: sg_string(entry[@"podcastName"]) ?: sg_string(entry[@"audiobook_title"]);
    NSString *track = sg_string(entry[@"track"]) ?: trackURI ?: episodeURI ?: audiobookURI;

    NSArray *artists = entry[@"artists"];
    if ([artists isKindOfClass:NSArray.class]) {
        play.artists = artists;
    } else if (artist.length) {
        play.artists = @[@{SGStatsArtistName: artist}];
    }

    if (!track.length && !title.length) {
        play.track = nil;
        play.title = nil;
        play.listenedMs = ms;
        [tally add:play];
        return;
    }
    if (!track.length && title.length) {
        track = [NSString stringWithFormat:@"spotipw:song:%@|%@", title.lowercaseString, (artist ?: @"").lowercaseString];
    }
    play.track = track ?: @"";
    play.title = title;
    play.started = started;
    play.zone = sg_integer(entry[@"zone"]);
    if (!play.zone) {
        play.zone = [NSTimeZone.localTimeZone secondsFromGMTForDate:[NSDate dateWithTimeIntervalSince1970:started]];
    }
    play.durationMs = sg_integer(entry[@"durationMs"]);
    play.listenedMs = ms;
    if (episodeURI || [entry[@"episode_name"] isKindOfClass:NSString.class]) play.kind = SGStatsKindPodcast;
    else if (audiobookURI) play.kind = SGStatsKindAudiobook;
    else if (trackURI || [entry[@"master_metadata_track_name"] isKindOfClass:NSString.class] || [entry[@"trackName"] isKindOfClass:NSString.class]) play.kind = SGStatsKindMusic;
    else play.kind = SGStatsKindOther;
    play.local = ![track hasPrefix:@"spotify:"];
    play.album = sg_string(entry[@"album"]) ?: sg_string(entry[@"master_metadata_album_album_name"]) ?: sg_string(entry[@"albumName"]);
    play.albumURI = sg_string(entry[@"albumUri"]) ?: sg_string(entry[@"albumURI"]);
    play.artwork = sg_string(entry[@"artwork"]);
    play.context = sg_string(entry[@"context"]);
    play.playback = sg_string(entry[@"playback"]);
    play.source = 1;
    play.importKey = [self importKeyFor:play];

    if (![play qualifies]) {
        [tally add:play];
        return;
    }
    [self writePlay:play];
    [tally add:play];
}

- (SGStatsTally *)importDocuments:(NSArray<SGStatsDocument *> *)documents {
    SGStatsTally *tally = [SGStatsTally new];
    sg_note(SGStatsTransferDidChangeNotification);
    @synchronized (self) {
        if (![self open]) {
            tally.failed++;
            return tally;
        }
        _importing = YES;
        sg_exec(_database, @"BEGIN");
        for (SGStatsDocument *document in documents) {
            @autoreleasepool {
                NSError *problem = nil;
                NSData *data = [document readWithError:&problem];
                id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:&problem] : nil;
                if (!json) {
                    tally.unreadable++;
                    continue;
                }
                NSArray *entries = nil;
                if ([json isKindOfClass:NSArray.class]) {
                    entries = json;
                } else if ([json isKindOfClass:NSDictionary.class]) {
                    id plays = ((NSDictionary *)json)[@"plays"];
                    entries = [plays isKindOfClass:NSArray.class] ? plays : @[ json ];
                }
                for (id entry in entries) {
                    if ([entry isKindOfClass:NSDictionary.class]) [self importEntry:entry tally:tally];
                }
            }
        }
        sg_exec(_database, @"COMMIT");
        _importing = NO;
    }
    sg_touch();
    sg_note(SGStatsDidChangeNotification);
    sg_note(SGStatsTransferDidChangeNotification);
    return tally;
}

#pragma mark - Export

- (NSURL *)exportToFolder:(NSURL *)folder error:(NSError **)error {
    @synchronized (self) {
        if (![self open]) {
            if (error) *error = [NSError errorWithDomain:@"spotifyglass.stats" code:1 userInfo:@{NSLocalizedDescriptionKey: @"The history could not be read."}];
            return nil;
        }
        [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
        NSDateFormatter *name = [NSDateFormatter new];
        name.dateFormat = @"dMMMMy";
        NSURL *file = [folder URLByAppendingPathComponent:[NSString stringWithFormat:@"spotipw-listening-history-%@.json", [name stringFromDate:NSDate.date]]];

        NSISO8601DateFormatter *stamp = [NSISO8601DateFormatter new];
        NSMutableString *json = [NSMutableString stringWithFormat:@"{\"format\":\"%@\",\"version\":%ld,\"exported\":\"%@\",\"plays\":[",
                                 @"spoti.pw-listening-history", (long)1, [stamp stringFromDate:NSDate.date]];

        sqlite3_stmt *statement = sg_prepare(_database, @"SELECT id, started, zone, ms, duration, track, title, artist, artists, album, album_uri, artwork, context, local, kind, source, import_key FROM plays ORDER BY started, id");
        if (!statement) {
            if (error) *error = [NSError errorWithDomain:@"spotifyglass.stats" code:1 userInfo:@{NSLocalizedDescriptionKey: @"The history could not be read."}];
            return nil;
        }
        BOOL first = YES;
        while (sqlite3_step(statement) == SQLITE_ROW) {
            SGStatsPlay *play = [SGStatsPlay new];
            play.row = sqlite3_column_int64(statement, 0);
            play.started = sqlite3_column_int64(statement, 1);
            play.zone = sqlite3_column_int64(statement, 2);
            play.listenedMs = sqlite3_column_int64(statement, 3);
            play.durationMs = sqlite3_column_int64(statement, 4);
            play.track = sg_text(statement, 5);
            play.title = sg_text(statement, 6);
            play.album = sg_text(statement, 9);
            play.albumURI = sg_text(statement, 10);
            play.artwork = sg_text(statement, 11);
            play.context = sg_text(statement, 12);
            play.local = sqlite3_column_int(statement, 13) != 0;
            play.kind = sqlite3_column_int64(statement, 14);
            play.source = sqlite3_column_int64(statement, 15);
            play.importKey = sg_text(statement, 16);
            NSData *artists = [sg_text(statement, 8) dataUsingEncoding:NSUTF8StringEncoding];
            if (artists) play.artists = [NSJSONSerialization JSONObjectWithData:artists options:0 error:nil];

            NSData *one = [NSJSONSerialization dataWithJSONObject:[play dictionary] options:0 error:nil];
            if (!one) continue;
            if (!first) [json appendString:@","];
            [json appendString:[[NSString alloc] initWithData:one encoding:NSUTF8StringEncoding]];
            first = NO;
        }
        sqlite3_finalize(statement);
        [json appendString:@"]}"];

        BOOL written = [[json dataUsingEncoding:NSUTF8StringEncoding] writeToURL:file options:NSDataWritingAtomic error:error];
        sg_note(SGStatsTransferDidChangeNotification);
        return written ? file : nil;
    }
}

@end
