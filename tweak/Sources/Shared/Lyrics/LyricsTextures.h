// The GPU-side description of one laid-out line: the glyph atlas its words are drawn from, the word
// records and the line's own values. The renderer (LyricsRenderer.h) draws a line from one of these.
//
// The layout is the mod's own, since Chroma's shader sources are not in the binary: `glyphs` is an
// 8-bit coverage atlas of each distinct word bitmap; `words` holds three RGBA32Float texels per word
// (atlas rect u0,v0,u1,v1; frame x,y,width,height; start,end,part,index); `data` holds four texels of
// the line's values (align, height, ink; start, end, parts, break; em, width, backing, rows; words,
// estimated, side, unused). `wordData` is the same word records as a vertex buffer.
#import <Metal/Metal.h>
#import <simd/simd.h>
#import "LyricsDocument.h"

@class SGLyrTypesetter;

typedef struct {
    vector_float4 frame;   // x, y, width, height in points
    vector_float4 uv;      // the word's rect in the atlas, 0...1
    vector_float4 timing;  // start and end in milliseconds, the part, its index in the box
} SGLyrWordGPU;

@interface SGLyrTextures : NSObject
@property (nonatomic, readonly) id<MTLTexture> glyphs, words, data;
@property (nonatomic, readonly) CGRect texRect;   // the atlas each word was packed into
@property (nonatomic, readonly) double texelsPerPoint;
@property (nonatomic, readonly) unsigned long long bytes;
@property (nonatomic, readonly) NSData *glyphBytes;   // the atlas's coverage, for caching
@property (nonatomic, readonly) NSData *wordData;     // SGLyrWordGPU, one per word

- (instancetype)initWithGlyphs:(id<MTLTexture>)glyphs words:(id<MTLTexture>)words data:(id<MTLTexture>)data
                      texRect:(CGRect)texRect scale:(double)scale bytes:(unsigned long long)bytes
                         kept:(NSData *)kept;

// Draws a box's words into an atlas with the fonts its parts are set in, packs them, and builds the
// textures. The atlas drawing is cached by identity, so a live re-layout of the same words only
// repacks them.
+ (instancetype)texturesForBox:(SGLyrBox *)box typesetter:(SGLyrTypesetter *)typesetter
                       device:(id<MTLDevice>)device texelsPerPoint:(double)scale;
+ (NSString *)identityForBox:(SGLyrBox *)box typesetter:(SGLyrTypesetter *)typesetter scale:(double)scale;
@end
