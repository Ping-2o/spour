// The stills the shader store shows: a taker draws each shader once in a Visualizer off screen and
// hands back its picture, and a strip watch takes the stills for the tiles of an SGTileStrip as it
// scrolls into a window. The remote store's previews come from the server; with no server, the
// shader's own stored source is what is drawn.
#import <UIKit/UIKit.h>
#import "Settings/SGTilePicker.h"
#import "Shared/Visualizer/ShaderInfo.h"

@interface SGRShaderStillTaker : NSObject
- (instancetype)initWithHost:(UIView *)host got:(void (^)(SGShaderInfo *info, UIImage *image))got;
- (void)want:(SGShaderInfo *)info;
- (void)fromCloud:(SGShaderInfo *)info;   // a shader the store has not downloaded yet
- (void)gave:(SGShaderInfo *)info image:(UIImage *)image;
- (void)queue:(NSArray<SGShaderInfo *> *)infos;
- (void)pause;
- (void)resume;
- (void)park;   // stop drawing until asked again
- (void)drawNext;
- (void)took:(SGShaderInfo *)info turn:(NSUInteger)turn;
@end

@interface SGRShaderStripWatch : UIView
@property (nonatomic, strong) SGTileStrip *strip;
@property (nonatomic, strong) SGRShaderStillTaker *taker;
@property (nonatomic, copy) void (^shown)(SGTileButton *tile, UIImage *image);
- (instancetype)initWithStrip:(SGTileStrip *)strip;
- (void)changed;
@end
