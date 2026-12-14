// The player background as Chroma's Metal shader: Cover, the now-playing cover as Apple's backdrop
// renderer draws it (Inline/Cover/Cover.metal), with Totality, the cover as the Moon in a total
// eclipse, as the fallback from the catalog (Shared/Shader/SGShaderCatalog.h) when Cover cannot
// build or a named shader is stored.
//
//     SGRPlayerShaderHost    a Metal-backed view over the field, drawing the shader and keeping the
//                            state pass's previous frame in a texture of its own
//     SGRPlayerShaderTicker  the display link that steps it
//
// The field stays under it: the host hides itself when the shader is missing or fails, so the
// player keeps the look it had and the reason is logged.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGRPlayerShaderHost : UIView
// The artwork the shader samples as its cover (texture slot 0); the same image again is a no-op.
- (void)setArtwork:(UIImage *)artwork;
// YES once a shader has built and drawn; NO while the host is hidden over the field.
@property (nonatomic, readonly) BOOL drawing;
// Steps one frame; the ticker calls it from the display link.
- (void)step:(CADisplayLink *)link;
@end

@interface SGRPlayerShaderTicker : NSObject
@property (nonatomic, weak) SGRPlayerShaderHost *host;
- (void)tick:(CADisplayLink *)link;
@end
