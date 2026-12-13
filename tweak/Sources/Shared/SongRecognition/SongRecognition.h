// Song recognition: what is playing around the phone, found through Shazam's discovery service and
// matched to a Spotify track, with the lyrics timed to the recording. Everything here is data and
// behaviour, so it answers under either look; Redesigned/SongRecognition draws it.
//
// The settings keys are the ones the dylib of Chroma 1.3.0 carries (01-core-dylib-strings.md):
// every one starts spotifyglass.songRecognition., so the redesign's own keys would carry .redesign.
// and these do not: the feature lives in Shared/.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SGModRow, SGModSection, SGSongFind;

#define SGSongRecognitionKeyKeepDays       @"spotifyglass.songRecognition.keepDays"
#define SGSongRecognitionKeyAsked          @"spotifyglass.songRecognition.asked"
#define SGSongRecognitionKeyAutoSync       @"spotifyglass.songRecognition.autoSync"
#define SGSongRecognitionKeySaveRecordings @"spotifyglass.songRecognition.saveRecordings"
#define SGSongRecognitionKeyHaptic         @"spotifyglass.songRecognition.haptic"
#define SGSongRecognitionKeyLyrics         @"spotifyglass.songRecognition.lyrics"
#define SGSongRecognitionKeyAutoPlay       @"spotifyglass.songRecognition.autoPlay"

// The defaults the rows read out: a week of recordings, everything after a match on, and the audio
// kept only when asked. `asked` remembers that the microphone explanation has been shown once.
NSInteger SGSongRecognitionKeepDays(void);
void SGSongRecognitionSetKeepDays(NSInteger days);
BOOL SGSongRecognitionSavesRecordings(void);
BOOL SGSongRecognitionAutoSyncs(void);
BOOL SGSongRecognitionHaptics(void);
BOOL SGSongRecognitionShowsLyrics(void);
BOOL SGSongRecognitionAutoPlays(void);
BOOL SGSongRecognitionHasAsked(void);
void SGSongRecognitionSetAsked(BOOL asked);

// Every find, newest first, read from disk once and kept in memory afterwards.
NSArray<SGSongFind *> *SGSongRecognitionFinds(void);
void SGSongRecognitionAddFind(SGSongFind *find);
void SGSongRecognitionRemoveFind(SGSongFind *find);
void SGSongRecognitionClearFinds(void);
// Deletes the recordings (not the finds) older than the retention setting, and returns how many went.
NSInteger SGSongRecognitionSweepRecordings(void);
// Posted on the main queue when the finds changed, with no object.
extern NSNotificationName const SGSongRecognitionFindsDidChangeNotification;

// The directory recordings and the finds list live in: Application Support/Spour/SongRecognition.
NSURL *SGSongRecognitionDirectory(void);

// The rows of the Song Recognition page; App/Pages.m puts the page together.
NSArray<SGModRow *> *SGSongRecognitionRows(void);
