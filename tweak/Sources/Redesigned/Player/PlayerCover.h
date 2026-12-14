// The player backdrop as Chroma's Cover shader: the now-playing cover tinted, blurred, three
// copies of it spun over each other, warped from the last cover when the track changes, and graded
// the way Apple's backdrop renderer does. The program is Inline/Cover/Cover.metal; its entry points
// are cover, tint, kawase, blend, warp, spin, spun, spread and backdrop.
//
//     SGRPlayerCoverShader   the pipelines and the working textures, drawn per frame into the host's
//                            drawable
//
// The host falls back to the named shader (Totality) when this cannot build, and logs why.
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>

@interface SGRPlayerCoverShader : NSObject
- (instancetype)initWithDevice:(id<MTLDevice>)device pixelFormat:(MTLPixelFormat)format;
// YES once every pipeline built; NO means -skipped says why and nothing is drawn.
@property (nonatomic, readonly) BOOL ready;
@property (nonatomic, copy, readonly) NSString *skipped;
// Draws one frame of the backdrop: `cover` is the now-playing cover, `drawable` the host's texture.
- (BOOL)encodeCover:(id<MTLTexture>)cover time:(double)time
           drawable:(id<MTLTexture>)drawable buffer:(id<MTLCommandBuffer>)buffer;
@end
