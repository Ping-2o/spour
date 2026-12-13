// What the redesign's lyrics look like, as the Adjust lyrics page sets it (LyricsAdjustPage.m): how
// large the words are set, how brightly the sung ones glow, how far the wave of the sweep travels, how
// soft the unsung words are blurred, and so on. Chroma keeps the same values under the same
// `spotifyglass.redesign.lyricsLook.*` keys, so a look carried over reads the same here.
//
// The per-track timing offset lives here too: it is the one number the source sheet adjusts, shifting
// every line of one track earlier or later when a source's timing runs ahead of the song.
#import <UIKit/UIKit.h>

#define SGRKeyLyricsLookSize @"spotifyglass.redesign.lyricsLook.size"
#define SGRKeyLyricsLookOtherScale @"spotifyglass.redesign.lyricsLook.otherScale"
#define SGRKeyLyricsLookSpacing @"spotifyglass.redesign.lyricsLook.spacing"
#define SGRKeyLyricsLookGlow @"spotifyglass.redesign.lyricsLook.glow"
#define SGRKeyLyricsLookGlowSpread @"spotifyglass.redesign.lyricsLook.glowSpread"
#define SGRKeyLyricsLookWave @"spotifyglass.redesign.lyricsLook.wave"
#define SGRKeyLyricsLookBlur @"spotifyglass.redesign.lyricsLook.blur"
#define SGRKeyLyricsLookSmoothness @"spotifyglass.redesign.lyricsLook.smoothness"
#define SGRKeyLyricsLookSync @"spotifyglass.redesign.lyricsLook.sync"
#define SGRKeyLyricsLookSyncByOutput @"spotifyglass.redesign.lyricsLook.syncByOutput"
#define SGRKeyLyricsLookStyle @"spotifyglass.redesign.lyricsLook.style"
#define SGRKeyLyricsLookStyleOwn @"spotifyglass.redesign.lyricsLook.styleOwn"
#define SGRKeyLyricsLookFade @"spotifyglass.redesign.lyricsLook.fade"
#define SGRKeyLyricsLookCascade @"spotifyglass.redesign.lyricsLook.cascade"
#define SGRKeyLyricsLookDim @"spotifyglass.redesign.lyricsLook.dim"
#define SGRKeyLyricsLookEdge @"spotifyglass.redesign.lyricsLook.edge"
#define SGRKeyLyricsLookLift @"spotifyglass.redesign.lyricsLook.lift"
#define SGRKeyLyricsLookBackingAlpha @"spotifyglass.redesign.lyricsLook.backingAlpha"
#define SGRKeyLyricsLookBackingScale @"spotifyglass.redesign.lyricsLook.backingScale"

// Posted on the main queue when any of the look's values changes, so every lyrics view reads it again.
extern NSNotificationName const SGRLyricsLookDidChangeNotification;

typedef struct {
    double size, otherScale, spacing;
    double glow, glowSpread, wave, blur, smoothness, sync;
    double fade, cascade, dim, edge, lift;
    double backingAlpha, backingScale;
    NSInteger style;
    BOOL styleOwn, syncByOutput;
} SGRLyricsLookValues;

// The look as stored: each field of the struct from its key, or its default when unset.
SGRLyricsLookValues SGRLyricsLookNow(void);
// A named field ("size", "glow", ...), the short names the keys are built from.
double SGRLyricsLookValue(NSString *field, double fallback);
void SGRSetLyricsLookValue(NSString *field, double value);
BOOL SGRLyricsLookFlag(NSString *field, BOOL fallback);
void SGRSetLyricsLookFlag(NSString *field, BOOL value);
// Every field with its default, for a page that lists them all.
NSDictionary<NSString *, NSNumber *> *SGRLyricsLookDefaults(void);
// Subtle (0), Default (1) or Bold (2): writes the values of that look and stores its index as the style.
void SGRApplyLyricsLookPreset(NSInteger preset);
// Puts every value back to its default.
void SGRResetLyricsLook(void);

// A track's timing offset in seconds, positive when the lyrics should come later. Kept by track id
// under `spotifyglass.redesign.lyricsOffset`, so a re-synced source stays right for that song.
extern NSNotificationName const SGRLyricsOffsetDidChangeNotification;
double SGRLyricsOffsetForTrack(NSString *trackID);
void SGRSetLyricsOffsetForTrack(NSString *trackID, double seconds);
void SGRResetLyricsOffsetForTrack(NSString *trackID);
