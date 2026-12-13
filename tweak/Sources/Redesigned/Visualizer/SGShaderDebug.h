// The Visualizer's debug helpers: the floating HUD over a shader, the stage that shows one full
// screen with it, and the stream delegate that logs a shader image download. They are the
// developer's, off unless a debug build asks for them.
#import <UIKit/UIKit.h>
#import <MediaPlayer/MediaPlayer.h>
#import "Shared/Visualizer/VisualizerView.h"

// The stats pill: it reads the view's debugReport while it is open, and can pause or stop it.
@interface SGShaderDebugHUD : UIView
@property (nonatomic, weak) SGVisualizerView *view;   // the shader it reports on
@property (nonatomic) double top;
- (void)refresh;
- (void)toggle;
- (void)keepOpen;
- (double)pillWidth;
- (void)place;
@end

// A full-screen shader with a close button and the HUD over it, following the now playing cover.
@interface SGShaderDebugStage : UIViewController
@property (nonatomic, copy) NSString *shader;
- (void)followCover;
- (void)update;
@end

// Logs what a shader image download receives; the URL session hands it the delegate methods.
@interface SGShaderDebugStreamDelegate : NSObject <NSURLSessionDataDelegate>
@property (nonatomic, readonly) NSUInteger received;
@end
