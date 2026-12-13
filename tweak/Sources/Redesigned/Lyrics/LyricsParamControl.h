// A shader parameter's control: its name and its switch, colour well or slider, stored under
// SGRKeyLyricsShaderParams for that shader. The page stacks the controls of one shader's manifest.
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

@class SGLyrParam;

@interface SGRLyricsParamControl : UIView
@property (nonatomic, copy, readonly) NSString *shader;
@property (nonatomic, strong, readonly) SGLyrParam *param;
- (instancetype)initWithShader:(NSString *)shader param:(SGLyrParam *)param;
// Frames itself for a width; the page stacks them.
+ (CGFloat)height;
- (void)readValue;   // from the store
- (void)stored;      // the control's value into the store
@end

@interface SGRLyricsParamsPage : UIViewController
- (instancetype)initWithShader:(NSString *)shader;
@end

// The row that opens the parameters of the shader in use.
SGModRow *SGRLyricsParamsRow(void);
