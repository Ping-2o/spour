// One shader parameter as a control: a switch for a toggle, a colour well for a colour, a menu for a
// choice and a slider for a number. It writes the value under the shader's params key and posts the
// change, so the Visualizer reads it on its next frame.
#import <UIKit/UIKit.h>
#import "Shared/Visualizer/ShaderParts.h"

@interface SGRShaderParamControl : UIView
@property (nonatomic, copy, readonly) NSString *shader;
@property (nonatomic, strong, readonly) SGShaderParam *param;
- (instancetype)initWithShader:(NSString *)shader param:(SGShaderParam *)param;
// Reads the stored value into the control, and writes the control's value out.
- (void)readValue;
- (void)stored;
@end
