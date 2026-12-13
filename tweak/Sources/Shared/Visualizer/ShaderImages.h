// The textures a shader samples: one slot per image it asked for, loaded from the downloaded image
// cache and faded in as they arrive, and let go when nothing draws them. The image data is the
// store's; this only turns a cached file into a texture.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <UIKit/UIKit.h>
#import "ShaderParts.h"

// A UIImage as a Metal texture, mipmapped or not; nil when the device or image cannot make one.
id<MTLTexture> SGShaderTextureFromImage(id<MTLDevice> device, UIImage *image, BOOL mips);
// Where a downloaded shader image is kept: Caches/spotifyglass/shader-images/<name>.png
NSString *SGShaderImageCacheDirectory(void);
NSString *SGShaderImageCachePath(SGShaderImage *image);

@interface SGShaderImageSet : NSObject
@property (nonatomic, readonly) id<MTLDevice> device;
@property (nonatomic, readonly) NSArray<SGShaderImage *> *images;
@property (nonatomic, readonly) BOOL drawing;   // something is drawing the textures
@property (nonatomic) BOOL still;               // nothing moves: load once, no fade
@property (nonatomic, copy) void (^changed)(void);
// Set the images to have: each new one loads into its slot, each gone one is let go.
- (instancetype)initWithDevice:(id<MTLDevice>)device;
- (void)setImages:(NSArray<SGShaderImage *> *)images;
// Load every image that is not loaded or loading. `changed` runs as each one settles.
- (void)load:(NSArray<SGShaderImage *> *)images;
// A texture arrived from elsewhere for `image`'s slot.
- (void)took:(id<MTLTexture>)texture forImage:(SGShaderImage *)image;
- (void)arrived:(SGShaderImage *)image;
- (void)setDrawing:(BOOL)drawing;
- (void)restSoon;
- (void)memoryWarning;
- (void)letGo;
- (id<MTLTexture>)textureForSlot:(NSUInteger)slot;
// Advances the fades by `dt`; writes the lowest ready amount into `lowest` when it is not NULL.
- (void)step:(float *)ready lowest:(float *)lowest dt:(double)dt;
@property (nonatomic, readonly) BOOL settled;   // every slot is at rest
@property (nonatomic, readonly) BOOL shown;     // at least one texture is ready to draw
@end
