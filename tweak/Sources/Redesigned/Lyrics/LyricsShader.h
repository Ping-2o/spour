// The redesign's lyrics shader: which shader draws the lyrics and how, and a Metal view that draws
// lines with the default one (Shared/Lyrics/LyricsRenderer.h). Chroma ships shaders as files and has
// a whole store of them; the mod has the default shader only, so an id it does not know draws that.
#import <UIKit/UIKit.h>

@class SGLyrText;

#define SGRKeyLyricsShader @"spotifyglass.redesign.lyricsShader"   // a shader's id; unset is the default
#define SGRKeyLyricsMode @"spotifyglass.redesign.lyricsMode"       // an SGRLyricsMode
#define SGRKeyLyricsShaderParams @"spotifyglass.redesign.lyricsShaderParams"   // by shader, then by parameter

// Chroma's own notification names, posted as the shader in use, the installed list or a parameter changes.
extern NSNotificationName const SGRLyricsShaderDidChangeNotification;
extern NSNotificationName const SGRLyricsShaderStoreDidChangeNotification;
extern NSNotificationName const SGRLyricsShaderParamsDidChangeNotification;

typedef NS_ENUM(NSInteger, SGRLyricsMode) {
    SGRLyricsModeKaraoke = 0,   // the words swept as they are sung
    SGRLyricsModeFlow = 1,     // the whole song lit, the shader free to move with the sound
};

SGRLyricsMode SGRLyricsModeNow(void);
NSString *SGRLyricsShaderNow(void);

// A Metal view of a few lines, drawn by the default shader at `time`. It reads the lyrics look
// (LyricsLook.h) itself, so it redraws when the Adjust lyrics page changes one.
@interface SGRLyricsShaderView : UIView
@property (nonatomic, copy) NSArray<SGLyrText *> *lines;
@property (nonatomic) double time;   // seconds into the song
@property (nonatomic) double em;     // the largest text's point size
@property (nonatomic) BOOL flow;     // lights the whole song instead of sweeping it (held)
// The lines the Adjust lyrics page previews: short, with word times, so the sweep shows.
+ (NSArray<SGLyrText *> *)demoLines;
- (void)refresh;
@end
