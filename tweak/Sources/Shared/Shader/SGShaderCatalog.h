// Chroma's Metal shaders, as the tweak carries them: tweak/Resources/Chroma/Shaders holds the 46
// sources and a manifest with each one's display name, kind (bar, logo, scene, contract), frame
// rate, scale and description; a downloaded shader may add parameters, text, images, uses and a
// preset. This reads that manifest, hands out a fully described entry, and compiles its source on
// the shared Metal device, keeping each compiled library and pipeline for the next draw.
//
// The sources are Chroma's own programs: they keep its entry points (chromaVertex and
// chromaFragment, chromaStateFragment, the lyrics chromaLine*/chromaBackground*, and the
// chromaHost*/chromaPresent* compose passes) and its ChromaFrame uniform at buffer 0 with the
// lyrics line block at buffer 1. The fixed texture slots are listed in SGShaderTextureSlot.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import "Shared/Visualizer/ShaderParts.h"

// What a shader asks of the runtime, from the manifest's "uses" tokens.
typedef NS_OPTIONS(NSUInteger, SGShaderUse) {
    SGShaderUseTilt = 1 << 0,
    SGShaderUseMips = 1 << 1,
    SGShaderUseLyrics = 1 << 2,
    SGShaderUseClip = 1 << 3,
    SGShaderUseState = 1 << 4,
    SGShaderUseHDR = 1 << 5,
    SGShaderUseSmooth = 1 << 6,
};

// The fixed uniform buffers Chroma binds: the frame block, and on the lyrics path the line block.
typedef NS_ENUM(NSInteger, SGShaderBufferSlot) {
    SGShaderBufferFrame = 0,
    SGShaderBufferLine = 1,
};

// The fixed texture slots of the background/frame shaders (the line pass has its own below).
typedef NS_ENUM(NSInteger, SGShaderTextureSlot) {
    SGShaderTextureCover = 0,
    SGShaderTextureClip = 1,
    SGShaderTextureSound = 3,
    SGShaderTextureLyrics = 5,
    SGShaderTextureState = 6,
    SGShaderTextureLogo = 10,
};

// The lyrics line pass's textures.
typedef NS_ENUM(NSInteger, SGShaderLineTextureSlot) {
    SGShaderLineTextureGlyph = 0,
    SGShaderLineTextureWord = 1,
    SGShaderLineTextureData = 2,
};

// The entry points Chroma's programs declare, grouped by the pass they serve.
typedef NS_ENUM(NSInteger, SGShaderEntryPoint) {
    SGShaderEntryPointScene = 0,   // chromaVertex / chromaFragment
    SGShaderEntryPointState,       // chromaVertex / chromaStateFragment
    SGShaderEntryPointLine,        // chromaLineVertex / chromaLineFragment
    SGShaderEntryPointBackground,  // chromaBackgroundVertex / chromaBackgroundFragment
    SGShaderEntryPointHost,        // chromaHostVertex / chromaHostCopy
    SGShaderEntryPointPresent,     // chromaPresentVertex / chromaPresentFragment
};

NSString *SGShaderEntryPointVertex(SGShaderEntryPoint point);
NSString *SGShaderEntryPointFragment(SGShaderEntryPoint point);

// The manifest's "uses" tokens and the bitmask they stand for.
SGShaderUse SGShaderUseFromTokens(NSArray<NSString *> *tokens);
NSArray<NSString *> *SGShaderUseTokens(SGShaderUse uses);

// The formats of Chroma's render targets: 16-bit float for HDR work, 8-bit for the intermediates,
// BGRA8 on screen.
MTLPixelFormat SGShaderHDRPixelFormat(void);
MTLPixelFormat SGShaderIntermediatePixelFormat(void);
MTLPixelFormat SGShaderPresentPixelFormat(void);

// The directories that may hold Chroma's shaders (each one is a Chroma/Shaders root), in the order
// they are tried: the app bundle's spotifyglass.bundle first, then beside the dylib, the old
// jailbroken install paths, then the source tree. Empty when the bundle is nowhere.
NSArray<NSString *> *SGShaderSearchDirectories(void);

// The byte lengths of the fixed blocks Chroma binds: the background ChromaFrame (304), the lyrics
// frame block (0x4a0, each shader reads the prefix it declares) and the line block (0xa0). The full
// block is the largest ChromaFrame any shader declares (the state-keeping bar and scene shaders,
// measured with the Metal compiler): a renderer must bind at least that much.
extern NSUInteger const SGShaderFrameLength;
extern NSUInteger const SGShaderLyricsFrameBlockLength;
extern NSUInteger const SGShaderLineBlockLength;
extern NSUInteger const SGShaderFullFrameBlockLength;

// One shader, fully described: the embedded manifest line, or a downloaded shader's JSON.
@interface SGShaderEntry : NSObject
@property (nonatomic, copy, readonly) NSString *identifier;   // stable id (embedded: the name)
@property (nonatomic, copy, readonly) NSString *name;         // internal name, e.g. "BarKitty"
@property (nonatomic, copy, readonly) NSString *displayName;  // what Chroma calls it
@property (nonatomic, copy, readonly) NSString *kind;         // bar, logo, lyrics, scene, contract
@property (nonatomic, copy, readonly) NSString *summary;      // the manifest's description
@property (nonatomic, readonly) NSInteger contract;            // manifest contract version
@property (nonatomic, readonly) double frameRate, scale;
@property (nonatomic, readonly) SGShaderUse uses;
@property (nonatomic, copy, readonly) NSArray<SGShaderParam *> *params;
@property (nonatomic, copy, readonly) NSArray<SGShaderText *> *texts;
@property (nonatomic, copy, readonly) NSArray<SGShaderImage *> *images;
@property (nonatomic, copy, readonly) NSString *presetID;
@property (nonatomic, readonly) NSInteger presetVersion;
@property (nonatomic, copy, readonly) NSArray<NSString *> *presetTags;
@property (nonatomic, copy, readonly) NSString *source;        // the MSL text
@property (nonatomic, readonly) BOOL downloaded;              // came from the Workshop
@end

@interface SGShaderCatalog : NSObject
+ (instancetype)sharedCatalog;

@property (nonatomic, readonly) id<MTLDevice> device;         // the device every library is built on
@property (nonatomic, readonly) NSArray<SGShaderEntry *> *entries;  // embedded, then downloaded
@property (nonatomic, copy, readonly) NSString *lastError;    // why the last lookup failed, or nil

- (SGShaderEntry *)entryNamed:(NSString *)name;
- (SGShaderEntry *)entryWithIdentifier:(NSString *)identifier;
- (NSArray<SGShaderEntry *> *)entriesOfKind:(NSString *)kind;
// The entry named when it is of `kind` (any kind when nil), else `fallback`; a wrong or missing
// choice is logged and kept in lastError.
- (SGShaderEntry *)entryNamed:(NSString *)name kind:(NSString *)kind fallback:(NSString *)fallback;

// The source compiled and cached by identifier. A lyrics shader is compiled with
// MTLLanguageVersion2_4, the option Chroma sets on that path; the rest take the default options.
- (id<MTLLibrary>)libraryForEntry:(SGShaderEntry *)entry;
- (id<MTLFunction>)functionNamed:(NSString *)function inEntry:(SGShaderEntry *)entry;

// A pipeline from two of the entry's functions, optionally with Chroma's alpha blending, and the
// format the entry's work should use (16-bit float when it uses HDR, 8-bit otherwise).
- (id<MTLRenderPipelineState>)pipelineForEntry:(SGShaderEntry *)entry
                                       vertex:(NSString *)vertex
                                     fragment:(NSString *)fragment
                                  pixelFormat:(MTLPixelFormat)format
                                     blending:(BOOL)blending;
// A lyrics pass by name: line, backdrop, lineMap, over (blended) or keep (the state pass).
- (id<MTLRenderPipelineState>)lyricsPipelineForEntry:(SGShaderEntry *)entry
                                               pass:(NSString *)pass
                                             format:(MTLPixelFormat)format;
- (MTLPixelFormat)workingPixelFormatForEntry:(SGShaderEntry *)entry;
// The buffer and texture indices the shader's source declares ([[buffer(n)]], [[texture(n)]]),
// so a renderer binds exactly what it reads.
- (NSIndexSet *)bufferSlotsForEntry:(SGShaderEntry *)entry;
- (NSIndexSet *)textureSlotsForEntry:(SGShaderEntry *)entry;

// Workshop merge: downloaded entries replace an embedded one with the same identifier.
- (void)setServerEntries:(NSArray<SGShaderEntry *> *)downloaded;

// Forget every compiled library and pipeline, as a memory warning asks.
- (void)clearCache;

// The older, name-only calls, kept for the Visualizer's view.
- (NSString *)sourceNamed:(NSString *)name;
- (id<MTLLibrary>)libraryNamed:(NSString *)name;
- (id<MTLFunction>)functionNamed:(NSString *)function inShader:(NSString *)name;
- (id<MTLRenderPipelineState>)pipelineNamed:(NSString *)name vertex:(NSString *)vertex
                                  fragment:(NSString *)fragment pixelFormat:(MTLPixelFormat)format;
@end
