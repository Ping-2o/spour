// Stats: the listening history behind Listening stats and Recaps, kept on this iPhone only in a
// SQLite file under the mod's own Documents folder. A play is written once it counts (30 seconds,
// or half of a shorter song), enriched later with the album, artwork and artist URIs Spotify's
// metadata gives, and read back by period for the pages and the recap builder. Spotify's Extended
// streaming history and the mod's own export can be imported into the same file.
#import <Foundation/Foundation.h>

// The master switch (on unless switched off), the change token the pages observe, and the unit
// choice of the pages' duration labels.
#define SGKeyStats @"spotifyglass.stats"
#define SGKeyStatsHistory @"spotifyglass.stats.history"
#define SGKeyStatsInMinutes @"spotifyglass.stats.inMinutes"
#define SGKeyStatsLastCover @"spotifyglass.stats.lastCover"

// Posted on the main thread. DidChange after a play is written, cleared or imported; WillClear
// before a clear wipes the file; TransferDidChange while an import or export runs; CoversDidChange
// when a fetched cover is filed.
extern NSNotificationName const SGStatsDidChangeNotification;          // spotifyglass.statsDidChange
extern NSNotificationName const SGStatsWillClearNotification;          // spotifyglass.statsWillClear
extern NSNotificationName const SGStatsTransferDidChangeNotification;  // spotifyglass.statsTransferDidChange
extern NSNotificationName const SGStatsCoversDidChangeNotification;    // spotifyglass.statsCoversDidChange

// What a play was: music (songs), a podcast episode, an audiobook chapter, or anything else.
typedef NS_ENUM(NSInteger, SGStatsKind) {
    SGStatsKindMusic = 0,
    SGStatsKindPodcast = 1,
    SGStatsKindAudiobook = 2,
    SGStatsKindOther = 3,
};

// The shelves a chart can rank.
typedef NS_ENUM(NSInteger, SGStatsGroup) {
    SGStatsGroupTracks = 0,
    SGStatsGroupArtists = 1,
    SGStatsGroupAlbums = 2,
};

// The periods the page steps through.
typedef NS_ENUM(NSInteger, SGStatsRange) {
    SGStatsRangeWeek = 0,
    SGStatsRangeMonth = 1,
    SGStatsRangeYear = 2,
    SGStatsRangeAll = 3,
};

// A period and the period before it, in epoch seconds, the way SGStatsSummary and the chart
// context carry them.
typedef struct {
    int64_t start;
    int64_t end;
    int64_t previousStart;
    int64_t previousEnd;
} SGStatsSpan;

// The play's own artist list: dictionaries of SGStatsArtistURI / SGStatsArtistName.
extern NSString *const SGStatsArtistURI;    // @"uri"
extern NSString *const SGStatsArtistName;   // @"name"

// Whether the history is kept at all.
BOOL SGStatsKeeping(void);
// Starts the player watcher once: called from a constructor in SGStatsWatcher.m.
void SGStatsStart(void);
// Documents/spoti.pw, where the history file, imports and exports live.
NSURL *SGStatsFolder(void);
// The kind of a track URI (spotify:track:, spotify:episode:, spotify:audiobook: / :chapter:).
SGStatsKind SGStatsKindOfURI(NSString *uri);

// The period a range covers around an anchor (a week, month or year containing it; everything from
// the first play for SGStatsRangeAll), and the period before it.
SGStatsSpan SGStatsSpanForRange(SGStatsRange range, NSDate *anchor, int64_t firstPlay);
NSString *SGStatsRangeName(SGStatsRange range);
// "12 h 30 min" / "750 min", and "3 h 12 min" for a recap.
NSString *SGStatsDurationText(int64_t ms, BOOL minutes);
