// The lyrics shader store, local: the default shader, and every shader installed in a folder under
// the app's Documents (a folder per shader with its manifest.json and shader.metal). Chroma's store
// is a server; this one reads what is on the phone, so it works with no network and no account. A
// shader's parameters are stored under SGRKeyLyricsShaderParams, plist values only (a colour is a
// "#RRGGBB" string).
#import "Settings/SGModPage.h"
#import "Shared/Lyrics/LyricsShaderInfo.h"
#import "LyricsShader.h"

// Where a shader is installed: Documents/LyricsShaders/<id>/{manifest.json,shader.metal}.
NSString *SGRLyricsShaderFolder(void);

// A shader's stored parameter, by shader id then parameter identifier; the fallback when unset.
id SGRLyricsShaderParam(NSString *shader, NSString *identifier, id fallback);
void SGRSetLyricsShaderParam(NSString *shader, NSString *identifier, id value);
// A colour parameter, stored as "#RRGGBB".
UIColor *SGRLyricsShaderColor(NSString *shader, NSString *identifier, UIColor *fallback);
void SGRSetLyricsShaderColor(NSString *shader, NSString *identifier, UIColor *color);

// The shaders installed: the default first, then the folder's, each with the manifest read beside
// its source. A folder with no readable manifest is listed with its damage, so it can be fixed.
@interface SGRLyricsShaderLibrary : NSObject
+ (instancetype)shared;
@property (nonatomic, copy, readonly) NSArray<SGLyricsShaderInfo *> *shaders;
- (void)reload;
- (SGLyricsShaderInfo *)shaderFor:(NSString *)identifier;
// Its own Metal source, or the default shader's when it has none.
- (NSString *)sourceFor:(NSString *)identifier;
@end

// The store page: the installed shaders, a checkmark against the one in use, its parameters under it.
@interface SGRLyricsShaderStore : SGPage
@end
// The row for the Lyrics page.
SGModRow *SGRLyricsShaderStoreRow(void);
