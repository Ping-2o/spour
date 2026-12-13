// Lock screen styles: a style is a CSS sheet, an HTML template and the fonts it asks for, run by a
// sandboxed JavaScript engine (SGLSEngine) that turns the song, the line and the clock into a display
// list, which SGLSPainter draws. Ported from Chroma's SGLockStyle family.
//
// Keys: the artwork and lyrics ones were already spour's (Shared/LockScreenArtwork,
// Shared/LockScreenLyrics); this header owns the style's own. A style needs no restart: the lock
// screen asks for one on every track.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SGLSFonts;

// The style picked for the lock screen, a style id such as "builtin:classic".
#define SGKeyLockStyle @"spotifyglass.lockscreen.style"
// Keep the style's animation going even where the clock is standing still.
#define SGKeyLockStyleAlwaysAnimated @"spotifyglass.lockscreen.alwaysanimated"
// The star button in the widget switches between the artwork and full-screen lyrics...
#define SGKeyLockStyleModeStar @"spotifyglass.lockscreen.modestar"
// ...and, unheld, stays on the mode it switched to instead of springing back.
#define SGKeyLockStyleModeStarUnheld @"spotifyglass.lockscreen.modestar.unheld"
// Draw the lyrics into the artwork itself.
#define SGKeyLockScreenLyricsArtwork @"spotifyglass.lockscreen.lyricsartwork"
// Clip the line to the artwork's shape rather than letting it overrun.
#define SGKeyLockScreenLyricsArtworkClip @"spotifyglass.lockscreen.lyricsartwork.clip"
// A JavaScript engine of the user's own, stored as source text; empty runs the built-in one.
#define SGKeyLockStyleEngine @"spotifyglass.lockstyle.engine.js"

// The app-group suites the lock screen and its widget share their files through. The signer's real
// group stands in for these (extension/AppGroups), so they are written as the plain names.
extern NSString *const SGLockStyleGroupArtwork;    // com.spotifyglass.lockartwork
extern NSString *const SGLockStyleGroupCover;      // com.spotifyglass.lockcover
extern NSString *const SGLockStyleGroupLyrics;     // com.spotifyglass.locklyrics
extern NSString *const SGLockStyleGroupPreview;    // com.spotifyglass.lockpreview
extern NSString *const SGLockStyleGroupEngine;     // com.spotifyglass.lockstyle.engine

// The container the lock screen's files live in, or nil. Falls back to the app's own Library when the
// process has no app group, so a style still previews on a build without the widget.
NSURL *SGLockStyleContainer(void);
NSUserDefaults *SGLockStyleDefaults(NSString *suite);

// One style as the Workshop lists and the engine runs it.
@interface SGLockStyle : NSObject
@property (nonatomic, copy) NSString *styleId;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *author;
@property (nonatomic, copy) NSString *css;
@property (nonatomic, copy) NSString *htmlTemplate;
@property (nonatomic, copy) NSArray<NSString *> *fonts;
@property (nonatomic, copy) NSString *versionId;
@property (nonatomic) NSInteger version;
@property (nonatomic, copy) NSDictionary *extra;
// 0 for a style that ships with the mod ("builtin:"), 1 for one downloaded or shared.
@property (nonatomic, readonly) NSInteger kind;
// The style as it is stored: every field above, the id and name included.
@property (nonatomic, readonly) NSDictionary *JSON;
+ (instancetype)styleWithJSON:(NSDictionary *)JSON;
@end

// Everything one frame of a style draws from: the current line and its neighbours, the track, the
// clock and the cover's palette. Built by SGLockStyleCardSample for previews.
@interface SGLockStyleCard : NSObject
@property (nonatomic, copy) NSString *kind;   // line, intro, gap, outro
@property (nonatomic, copy) NSString *line;
@property (nonatomic, copy) NSString *prev;
@property (nonatomic, copy) NSString *next;
@property (nonatomic, copy) NSString *translation;
@property (nonatomic, copy) NSString *time;
@property (nonatomic, copy) NSString *prevTime;
@property (nonatomic, copy) NSString *nextTime;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *lang;
@property (nonatomic) BOOL rtl;
@property (nonatomic) NSInteger index;
@property (nonatomic) NSInteger count;
@property (nonatomic) double progress;
@property (nonatomic, strong) NSDate *now;
@property (nonatomic, copy) NSArray<UIColor *> *palette;
// The card as the engine's data object: every field, the clock broken into its parts.
@property (nonatomic, readonly) NSDictionary *JSON;
+ (instancetype)sample;
+ (instancetype)sampleOfKind:(NSString *)kind;
@end

// The images a lock screen preview is made of.
@interface SGLockPreviewCard : NSObject
@property (nonatomic, strong) UIImage *card;
@property (nonatomic, strong) UIImage *blurred;
@property (nonatomic, strong) UIImage *backdrop;
@property (nonatomic, strong) UIImage *text;
@end

// What a refresh of the style library changed.
@interface SGLockStyleRefresh : NSObject
@property (nonatomic) NSUInteger added;
@property (nonatomic) NSUInteger updated;
@property (nonatomic) NSUInteger removed;
@property (nonatomic) NSUInteger downloadsUpdated;
@property (nonatomic) NSUInteger takenDown;
@property (nonatomic, strong) NSError *error;
@property (nonatomic, readonly) NSString *summary;
@end

// One thumbnail being drawn: everyone asking for the same style and size waits on the same ask.
@interface SGLockStyleThumbAsk : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, strong) SGLockStyle *style;
@property (nonatomic, strong) UIImage *cover;
@property (nonatomic) CGSize size;
@property (nonatomic, strong) NSMutableArray *waiters;
@end

// The styles on this phone: the built-in three, then whatever was downloaded into the container.
// Read fresh each time; the library posts SGLockStyleLibraryDidChange when a file lands or leaves.
extern NSNotificationName const SGLockStyleLibraryDidChange;
extern NSNotificationName const SGLockStyleFontsDidProgress;

NSArray<SGLockStyle *> *SGLockStyleBuiltins(void);
NSArray<SGLockStyle *> *SGLockStyleLibrary(void);
SGLockStyle *SGLockStyleWithID(NSString *styleId);
void SGLockStyleStoreSave(SGLockStyle *style);
BOOL SGLockStyleRemove(NSString *styleId);
// The style in use, the classic one until one is picked.
SGLockStyle *SGLockStyleCurrent(void);

// The thumbnail cache: one image per style and size, drawn once by the engine.
UIImage *SGLockStyleThumbnail(SGLockStyle *style, CGSize size, UIImage *cover);
