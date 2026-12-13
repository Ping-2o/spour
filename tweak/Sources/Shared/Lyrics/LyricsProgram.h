// The pipelines a lyrics renderer draws with, one per pass it may take: the words themselves, the
// artwork behind them, the line map, the overlay and the keep pass. A lyrics shader brings its own
// functions; this only holds what was built from them, and `uses`/`background`/`lyricLineMap` say
// which of the passes the shader asked for.
#import <Metal/Metal.h>

@interface SGLyrProgram : NSObject
@property (nonatomic) BOOL background, lyricLineMap;
@property (nonatomic) NSUInteger uses;
@property (nonatomic, strong) id<MTLRenderPipelineState> line, backdrop, lineMap, overPipeline, keep;

// Builds the program from a library: `line` from lyricsVertex/lyricsFragment, `backdrop` from
// lyricsBackdropVertex/lyricsBackdropFragment, and the rest from their own names when the library has
// them. A shader that defines only some of the passes gets only those pipelines; nil when even the
// words' pipeline could not be built, with `error` saying why.
+ (instancetype)programWithDevice:(id<MTLDevice>)device library:(id<MTLLibrary>)library
                          format:(MTLPixelFormat)format error:(NSError **)error;
@end
