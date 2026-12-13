// A video clip, or an animated artwork, as a Metal texture: AVPlayer decodes it, its video output
// hands over each frame as a pixel buffer, and a Core Video metal cache turns that into a texture
// with no copy. The Visualizer draws the texture in its shader when a shader asks for a clip.
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import <Metal/Metal.h>
#import <UIKit/UIKit.h>

@interface SGVisualizerClip : NSObject
@property (nonatomic, copy) NSURL *file;
@property (nonatomic) BOOL playing;
- (instancetype)initWithFile:(NSURL *)file device:(id<MTLDevice>)device;
- (void)playAsset:(AVAsset *)asset size:(CGSize)size;
- (void)setPlaying:(BOOL)playing;
// The frame now, and the pixel buffer it came from in `owner`, which the caller must keep until it
// has drawn it; nil when there is no new frame.
- (id<MTLTexture>)frameKeeping:(id __autoreleasing *)owner;
@end
