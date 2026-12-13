// Takes a small still of a shader for the store's rows: it lays the demo lines out, draws them into an
// offscreen Metal texture with the shader's own source, and hands back an image. One render at a time,
// asked once per shader, queued while the host is not ready.
#import <UIKit/UIKit.h>
#import "Shared/Lyrics/LyricsShaderInfo.h"

@interface SGRLyricsShaderStillTaker : NSObject
- (instancetype)initWithHost:(UIView *)host got:(void (^)(SGLyricsShaderInfo *info, UIImage *image))got;
- (void)want:(SGLyricsShaderInfo *)info;   // queues it unless it was already taken
- (void)pause;
- (void)resume;
- (void)park;                             // the host went away: drop what is queued
@end
