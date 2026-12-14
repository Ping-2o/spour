// The pipelines a lyrics renderer draws with, one per pass it may take: the words themselves, the
// artwork behind them, the line map, the overlay and the keep pass. A lyrics shader brings its own
// functions; this only holds what was built from them, and `uses`/`background`/`lyricLineMap` say
// which of the passes the shader asked for.
//
// A shader may instead be Chroma's lyrics contract (Resources/Chroma/Shaders/linemap.metal): a pair
// of passes, `chromaLineVertex`/`chromaLineFragment` for the words and
// `chromaBackgroundVertex`/`chromaBackgroundFragment` behind them, fed by ChromaLyricsFrame and
// ChromaLine rather than the mod's own frame and word quads. `chroma` says which contract a program
// was built from; the mod's `line` and Chroma's `chromaLine` are never both set.
#import <Metal/Metal.h>

@interface SGLyrProgram : NSObject
@property (nonatomic) BOOL background, lyricLineMap;
@property (nonatomic) NSUInteger uses;
@property (nonatomic, strong) id<MTLRenderPipelineState> line, backdrop, lineMap, overPipeline, keep;
// The Chroma lyrics contract, when the library is one of its shaders.
@property (nonatomic) BOOL chroma, chromaBackground;
@property (nonatomic, strong) id<MTLRenderPipelineState> chromaLine, chromaBackgroundPipeline;

// Builds the program from a library: `line` from lyricsVertex/lyricsFragment, `backdrop` from
// lyricsBackdropVertex/lyricsBackdropFragment, and the rest from their own names when the library has
// them. A library without those is tried as Chroma's lyrics contract instead: `chromaLine` from
// chromaLineVertex/chromaLineFragment and the background pair from chromaBackgroundVertex/
// chromaBackgroundFragment. A shader that defines only some of the passes gets only those pipelines;
// nil when no words' pipeline could be built at all, with `error` saying why.
+ (instancetype)programWithDevice:(id<MTLDevice>)device library:(id<MTLLibrary>)library
                          format:(MTLPixelFormat)format error:(NSError **)error;
@end
