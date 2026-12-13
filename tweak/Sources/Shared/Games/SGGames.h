// The playlist Games, ported from Chroma: six games made from a playlist's own songs, under Games in
// its ⋯ menu. This is the half that does not draw: the songs and the deck they are picked from, the
// clip a game plays, the lyric lines a lyric question hides a word in, best scores and the one image
// cache the panes share.
//
//     SGGameSong.m      SGGameSong, SGGameDeck, SGGameLyricLine, SGGameStat, SGGameClip, SGGameMusicSnapshot
//     SGGameListPage.m  a playlist page read into name, picture and songs
//     SGGameBest.m      the best score of each game, and the two choices the games remember
//     SGGameImage.m     the image cache
//     SGGameMusic.m     playing a song's preview as a clip, with the callbacks a game listens to
//     SGGameLyrics.m    a song's lines through the lyrics sources
//
// Keys (Chroma's own names, so a phone that ran Chroma keeps its settings):
#define SGKeyGamesBest @"spotifyglass.playlistGames.best"
#define SGKeyGamesPuzzleSize @"spotifyglass.playlistGames.puzzle.size"
#define SGKeyGamesLyricMusic @"spotifyglass.playlistGames.lyric.music"
#define SGKeyGamesCardMove @"spotifyglass.card.move"

#import <UIKit/UIKit.h>

@class SGGameSong;

typedef NS_ENUM(NSInteger, SGGameKind) {
    SGGameKindCover = 0,   // guess the song from its cover
    SGGameKindPuzzle,      // put the cover back together
    SGGameKindPairs,       // find the matching covers
    SGGameKindYears,       // order the songs by year
    SGGameKindLyric,       // finish the lyric
    SGGameKindSnippet,     // name the song from a clip
};
#define SGGameKindCount 6

NSString *SGGameName(SGGameKind kind);
NSString *SGGameSymbol(SGGameKind kind);
// One line under the name: what the game asks of the player.
NSString *SGGameLine(SGGameKind kind);
// How many rounds the game plays, and the most a round can be worth.
NSInteger SGGameRounds(SGGameKind kind);
NSInteger SGGameMaximumScore(SGGameKind kind);
// Pairs is a count of moves, so less is better; the rest are points.
BOOL SGGameLowerIsBetter(SGGameKind kind);

// One of the playlist's songs, as the games need it.
@interface SGGameSong : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *albumName;
@property (nonatomic, copy) NSString *albumURI;
@property (nonatomic, copy) NSString *isrc;
@property (nonatomic, copy) NSString *previewID;
@property (nonatomic, copy) NSURL *previewURL;
@property (nonatomic, copy) NSArray<NSString *> *artists;
@property (nonatomic, copy) NSURL *coverURL;
@property (nonatomic) NSInteger durationMs;
@property (nonatomic) NSInteger year;
@property (nonatomic, readonly) NSString *artistLine;
@property (nonatomic, readonly) NSString *trackID;
// A track model, a dictionary of Spotify's JSON or anything with uri/title/artist getters.
+ (instancetype)songWithModel:(id)model;
@end

// The playlist, shuffled into the decks each game draws from.
@interface SGGameDeck : NSObject
@property (nonatomic, copy) NSString *contextURI;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSURL *pictureURL;
@property (nonatomic, copy) NSArray<SGGameSong *> *songs;
@property (nonatomic, copy) NSArray<SGGameSong *> *coverSongs;   // songs whose cover arrived
@property (nonatomic, copy) NSArray<SGGameSong *> *yearSongs;    // songs whose year is known
// A song at `index`, wrapping.
- (SGGameSong *)pick:(NSUInteger)index from:(NSArray<SGGameSong *> *)songs;
// `count` decoys: other songs of the deck, the nearest by title length first so the answers read alike.
- (NSArray<SGGameSong *> *)decoysFor:(SGGameSong *)song count:(NSUInteger)count;
@end

// A line of a song's lyrics, in milliseconds.
@interface SGGameLyricLine : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic) NSInteger start;
@property (nonatomic) NSInteger end;
@end

// One row of a result card.
@interface SGGameStat : NSObject
@property (nonatomic, copy) NSString *art;   // an SF Symbol name
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *value;
+ (instancetype)statWithArt:(NSString *)art title:(NSString *)title value:(NSString *)value;
@end

// The piece of a song a game plays: where it starts and how long it runs.
@interface SGGameClip : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSURL *previewURL;   // what SGGameMusic plays; nil makes the clip dry
@property (nonatomic) NSUInteger start;
@property (nonatomic) double duration;
@end

// What the player is doing, read once per game so a pane can stop and restore it.
@interface SGGameMusicSnapshot : NSObject
@property (nonatomic, copy) NSString *track;
@property (nonatomic, copy) NSString *uid;
@property (nonatomic, copy) NSString *context;
@property (nonatomic) double position;
@property (nonatomic) BOOL playing;
@property (nonatomic) BOOL hasOptions;
@property (nonatomic) BOOL shuffling;
@property (nonatomic) BOOL repeatingContext;
@property (nonatomic) BOOL repeatingTrack;
@property (nonatomic) BOOL singEnabled;
@property (nonatomic) float singLevel;
@property (nonatomic) float singReduced;
@property (nonatomic, copy) NSArray<NSNumber *> *stemLevels;
@property (nonatomic, copy) NSArray<NSNumber *> *stemMuted;
@property (nonatomic, copy) NSArray<NSNumber *> *stemSoloed;
@property (nonatomic) BOOL dry;
@end

// A playlist page, read: what the games are made from.
@interface SGGameListPage : NSObject
@property (nonatomic) BOOL truncated;
@property (nonatomic) NSInteger length;
@property (nonatomic) NSInteger position;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *shape;
@property (nonatomic, copy) NSString *contextURI;
@property (nonatomic, copy) NSURL *picture;
@property (nonatomic, copy) NSArray<SGGameSong *> *items;
@end

// Reads a playlist page (or any view on one) into a list page. Best effort: every field is asked for
// by name and left out when the model does not answer, since Spotify's playlist model is private and
// changes between builds.
SGGameListPage *SGGameListPageFromObject(id object);
SGGameDeck *SGGameDeckFromListPage(SGGameListPage *list);

// The best score of `kind`, and whether `score` beats it (no answer yet counts as beaten).
NSInteger SGGameBest(SGGameKind kind);
BOOL SGGameRecordBest(SGGameKind kind, NSInteger score);
// The two choices the games remember: the puzzle's side count and whether the lyric game plays music.
NSInteger SGGamePuzzleSide(void);
void SGGameSetPuzzleSide(NSInteger side);
BOOL SGGameLyricMusic(void);
void SGGameSetLyricMusic(BOOL on);

// The image at `url`, from a cache; done on the main queue, nil when it failed. A nil url is a no-op.
void SGGameLoadImage(NSURL *url, void (^done)(UIImage *image));

// A song's lyric lines through the lyrics sources; done on the main queue, nil when none were found.
void SGGameFetchLyricLines(SGGameSong *song, void (^done)(NSArray<SGGameLyricLine *> *lines));
