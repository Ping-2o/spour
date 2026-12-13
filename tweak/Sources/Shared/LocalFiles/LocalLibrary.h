// The local library: the songs in On My iPhone › Spotify, grouped into albums and artists, kept in a
// cache beside them and found again by file or by URI. Chroma's own classes are SGLocalLibrary,
// SGLocalSong, SGLocalAlbum, SGLocalArtist, SGLocalTrack, SGLocalMatch, SGLocalFolderListing and
// SGLocalSaveItem (01-core-dylib-members.md); their behaviour is rebuilt here from those method lists,
// from Chroma's strings and from the way Spotify names a local file (spotify:local:...).
//
// The files live in the app's Documents folder, which the Files app shows as On My iPhone › Spotify.
// Everything here runs off the main thread except the completion blocks, which are called on it.
#import <Foundation/Foundation.h>
#import "SGTags.h"

typedef NS_ENUM(NSInteger, SGLocalSort) {
    SGLocalSortTitle = 0,
    SGLocalSortArtist,
    SGLocalSortAlbum,
    SGLocalSortRecent,
};

extern NSString *const SGLocalUnknownAlbum;    // "Unknown Album"
extern NSString *const SGLocalUnknownArtist;   // "Unknown Artist"
extern NSString *const SGLocalVariousArtists;  // "Various Artists"

// On My iPhone › Spotify: the app's Documents folder.
NSString *SGLocalRootPath(void);
// The mod's own folder inside it: spoti.pw/LocalFiles, with Thumbs under it.
NSString *SGLocalLibraryPath(void);
NSString *SGLocalThumbsPath(void);
// Whether `path` names a file the library plays (mp3, m4a, flac, wav, aiff, ...).
BOOL SGLocalAudioFile(NSString *path);

#pragma mark - tracks

// A track as Spotify's local file support names it: the URI and the four fields read back out of it.
@interface SGLocalTrack : NSObject
@property (nonatomic, copy) NSString *URI;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *title;
@property (nonatomic) NSInteger seconds;
+ (instancetype)trackWithURI:(NSString *)URI;
@end

// A track Spotify itself lists as a local file, which is how the mod's library is reconciled with
// Spotify's own list: the URI it plays under, the words it shows, the file behind them and a cover.
@interface SGLocalListedTrack : NSObject
@property (nonatomic, copy) NSString *URI;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *contentURI;
@property (nonatomic, copy) NSString *cover;
@end

#pragma mark - songs

// One file on the phone, with the tags read out of it. `title`, `artist` and `album` fall back to the
// file's name and its folder when the tags say nothing, which is what makes an untagged folder readable.
@interface SGLocalSong : NSObject
@property (nonatomic, strong) NSURL *file;
@property (nonatomic, copy) NSString *relativePath;
@property (nonatomic, copy) NSString *folder;
@property (nonatomic, copy) NSString *tagTitle;
@property (nonatomic, copy) NSString *tagArtist;
@property (nonatomic, copy) NSString *tagAlbum;
@property (nonatomic, copy) NSString *albumArtist;
@property (nonatomic, copy) NSString *genre;
@property (nonatomic) NSInteger year;
@property (nonatomic) NSInteger trackNumber;
@property (nonatomic) NSInteger trackCount;
@property (nonatomic) NSInteger discNumber;
@property (nonatomic) double duration;
@property (nonatomic) unsigned long long size;
@property (nonatomic, strong) NSDate *added;
@property (nonatomic) BOOL hasCover;
@property (nonatomic) BOOL hasFolderCover;
@property (nonatomic) BOOL explicitRated;
@property (nonatomic, copy) NSString *format;
@property (nonatomic) double bitRate;
@property (nonatomic) BOOL writable;
@property (nonatomic, copy) NSString *URI;
@property (nonatomic) BOOL listed;
@property (nonatomic, copy) NSString *listedCover;

@property (nonatomic, readonly) NSString *title;
@property (nonatomic, readonly) NSString *artist;
@property (nonatomic, readonly) NSString *album;
@property (nonatomic, readonly) NSString *shelfArtist;   // album artist, else artist
@property (nonatomic, readonly) NSString *albumTitle;
@property (nonatomic, readonly) BOOL untagged;
@property (nonatomic, readonly) BOOL wantsTags;          // untagged, or no artwork
@property (nonatomic, readonly) NSString *builtURI;      // spotify:local:artist:album:title:seconds
@property (nonatomic, readonly) NSString *identity;      // size and date, what makes a cache entry stale
@property (nonatomic, readonly) NSString *readIdentity;

// What the cache stores, and back.
- (NSDictionary *)dictionary;
+ (instancetype)songWithDictionary:(NSDictionary *)dictionary;
@end

#pragma mark - groups

@interface SGLocalAlbum : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSArray<SGLocalSong *> *songs;
@property (nonatomic) NSInteger year;
@property (nonatomic, strong) NSDate *added;
@property (nonatomic) double duration;
// The first song with artwork, the one the album shows.
@property (nonatomic, readonly) SGLocalSong *coverSong;
@end

@interface SGLocalArtist : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSArray<SGLocalAlbum *> *albums;
@property (nonatomic, copy) NSArray<SGLocalSong *> *songs;
// Whether every song of the artist is in one folder, as an artist folder usually is.
@property (nonatomic, readonly) BOOL ownFolder;
@end

// What one folder holds: the folders under it and the songs directly in it.
@interface SGLocalFolderListing : NSObject
@property (nonatomic, copy) NSArray<NSString *> *folders;   // names, relative to the folder asked for
@property (nonatomic, copy) NSArray<SGLocalSong *> *songs;
@end

#pragma mark - matching

// A candidate the tags of a song could be replaced with, from Apple Music's search (the "iTunes did not
// answer" of Chroma's strings is the lookup failing).
@interface SGLocalMatch : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *albumArtist;
@property (nonatomic, copy) NSString *genre;
@property (nonatomic, copy) NSString *source;
@property (nonatomic, copy) NSString *catalogID;
@property (nonatomic) NSInteger year;
@property (nonatomic) NSInteger track;
@property (nonatomic) NSInteger trackCount;
@property (nonatomic) NSInteger disc;
@property (nonatomic) double duration;
@property (nonatomic) BOOL explicitRating;
@property (nonatomic, strong) NSURL *coverURL;

+ (instancetype)matchWithDictionary:(NSDictionary *)dictionary;
// 0...1: how well this candidate fits `song`, by title, artist, album and length.
- (double)scoreForSong:(SGLocalSong *)song;
@end

// Asks Apple Music for candidates for `song`; `done` is called on the main queue with them best first,
// and `problem` is the reason there are none when the lookup failed.
void SGLocalSuggestForSong(SGLocalSong *song, void (^done)(NSArray<SGLocalMatch *> *matches, NSString *problem));

#pragma mark - saving

// One tag write: what was asked for and what came of it.
@interface SGLocalSaveItem : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *resultURI;
@property (nonatomic, strong) NSURL *file;
@property (nonatomic, strong) SGLocalTags *tags;
@property (nonatomic) NSInteger change;
@property (nonatomic, strong) NSData *cover;
@property (nonatomic, strong) NSError *error;
@end

// Writes edited tags back into a song's file and refreshes the library. Chroma's SGRLocalInfoEditor is
// the screen around this; the saving itself is here.
@interface SGLocalInfoEditor : NSObject
+ (SGLocalSaveItem *)saveTags:(SGLocalTags *)tags cover:(NSData *)cover forSong:(SGLocalSong *)song;
@end

#pragma mark - library

@interface SGLocalLibrary : NSObject
@property (nonatomic, readonly) NSArray<SGLocalSong *> *songs;
@property (nonatomic, readonly) NSArray<SGLocalAlbum *> *albums;
@property (nonatomic, readonly) NSArray<SGLocalArtist *> *artists;
@property (nonatomic, readonly) BOOL loaded;
@property (nonatomic, readonly) BOOL loading;

+ (instancetype)shared;
// Scans Documents again, reading only the files whose size or date changed. `done` is called on the
// main queue, once, even when a second reload was asked for while this one ran.
- (void)reload:(void (^)(void))done;
// Reloads only when the last scan is older than a minute and nothing is running.
- (void)reloadIfStale;
// A file or folder was renamed, moved or deleted: forget its cache entry and scan again.
- (void)renamed:(NSString *)path;
- (dispatch_queue_t)queue;

- (SGLocalFolderListing *)listFolder:(NSString *)relativePath;
- (NSUInteger)songCountUnder:(NSString *)relativePath;
- (SGLocalSong *)songForFile:(NSURL *)file;
- (SGLocalSong *)songForURI:(NSString *)URI;
- (NSArray<SGLocalSong *> *)songsSorted:(SGLocalSort)sort;
- (NSArray<SGLocalSong *> *)songsMatching:(NSString *)query;
- (NSArray<SGLocalAlbum *> *)albumsMatching:(NSString *)query;
- (NSArray<SGLocalArtist *> *)artistsMatching:(NSString *)query;
@end

// Reloads the library when the player moves to another track, for a file that changed while it played
// (the "deferred" switch). Started once, from the local files page.
@interface SGLocalDeferredReload : NSObject
+ (void)start;
@end
