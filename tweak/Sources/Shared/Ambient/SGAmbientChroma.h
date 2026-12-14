// Chroma's own Ambient scene, from the MSL it embeds in its binary (Resources/Chroma/Shaders/Inline/
// Ambient, recorded in Inline/manifest.json). SGAmbientRenderer asks for it first and keeps its
// small stand-in shader for a phone that cannot build these programs.
//
// What runs here: the real noise texture, two procedural place plates (sgaPlate) with their mip
// pyramid, the background pass (sgaBackground: plate, fire, lightning, mist, fog) and the composite
// pass (sgaComposite: the water lens, rain, grade and grain) into the drawable. The water map is
// empty for now (the bead/drop/wipe passes in Glass.metal are not encoded yet), so the glass shows
// no drops; everything else is Chroma's program, not a stand-in.
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import "Shared/Ambient/SGAmbientScene.h"

@interface SGAmbientChroma : NSObject
@property (nonatomic, readonly) BOOL ready;
@property (nonatomic, copy, readonly) NSString *skipped;   // why it is not ready
- (instancetype)initWithDevice:(id<MTLDevice>)device;
- (BOOL)prepare;
- (BOOL)encode:(SGAmbientSim *)sim grade:(float)grade into:(id<MTLCommandBuffer>)buffer
        buffer:(id<MTLTexture>)texture;
@end
