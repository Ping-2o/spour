// Runs a lock screen style's JavaScript: a CSS sheet, an HTML template and the song's data in, a
// display list out, which SGLSPainter draws.
//
// The engine's API surface, as the script sees it (globalThis.ChromaLockStyle):
//   version            the engine's version number
//   builtins           the ids of the styles that ship with the mod
//   sample(kind)       a sample card: { kind, line, prev, next, translation, time, ..., now, palette }
//   render(css, template, data, width, height) -> JSON text { list, problems }
//                      list is the display list SGLSPainter understands, problems the errors
//   check(css, template) -> JSON text { problems }
// And the two native functions it may call:
//   __measure(text, font) -> number        the width of the text in that font
//   __metrics(font) -> [ascent, descent]  the font's vertical metrics
// There is nothing else in the context: no network, no files, no timers, no bridge to Spotify or to
// the app's objects. The system JavaScriptCore object graph is all a style can reach.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SGLSFonts;

@interface SGLSEngine : NSObject
@property (nonatomic, readonly) NSInteger version;
@property (nonatomic, readonly) NSArray<NSString *> *builtins;
- (instancetype)initWithSource:(NSString *)source fonts:(SGLSFonts *)fonts;
// The style drawn at `width` × `height` points, or nil with `problem` set: the script's own errors,
// a limit hit, or a display list the painter could not finish.
- (UIImage *)renderCSS:(NSString *)css template:(NSString *)template data:(NSDictionary *)data width:(CGFloat)width height:(CGFloat)height problem:(NSString **)problem;
// The sample card the script's sample(kind) builds, as plain Foundation objects.
- (NSDictionary *)sampleOfKind:(NSString *)kind;
@end

// The engine script in use: the one stored under SGKeyLockStyleEngine, else the built-in fallback
// (a small CSS/text engine; the Workshop's engine.js replaces it when it is saved).
NSString *SGLSEngineSource(void);
