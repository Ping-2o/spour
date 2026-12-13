// The pictures a shader samples besides its images: the disc (the cover art), the logo (the artist's
// name, drawn) and the photo. Each is a texture fading in, kept by key so changing the track does not
// throw away the one already on screen until the next has arrived.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <UIKit/UIKit.h>
#import "VisualizerView.h"

@interface SGVisualizerPicture : NSObject
@property (nonatomic, strong) id<MTLTexture> texture;
@property (nonatomic, strong) id<MTLTexture> second;   // the one fading out under it
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *from;
@property (nonatomic) float ready, real, aspect;
@property (nonatomic) BOOL current;
@property (nonatomic, copy) NSString *asked;
@property (nonatomic) NSUInteger asks;
@property (nonatomic) double retryAt, retryIn;
@end

@interface SGVisualizerPictures : NSObject
@property (nonatomic, readonly) NSUInteger uses;
@property (nonatomic, readonly) BOOL drawing;
@property (nonatomic) BOOL still;
@property (nonatomic) BOOL demo;
@property (nonatomic, copy) NSString *demoArtist;
@property (nonatomic, strong) UIImage *cover;
- (instancetype)initWithDevice:(id<MTLDevice>)device;
- (SGVisualizerPicture *)disc;
- (UIColor *)discMaterial;
- (SGVisualizerPicture *)logo;
- (SGVisualizerPicture *)photo;
- (NSString *)track;
- (NSString *)album;
- (void)setCover:(UIImage *)cover;
- (void)setDemo:(BOOL)demo;
- (void)setUses:(NSUInteger)uses;
- (void)setDrawing:(BOOL)drawing;
- (void)dropPhotoTicket;
- (BOOL)eases;
- (void)update;
- (void)took:(id<MTLTexture>)texture second:(id<MTLTexture>)second key:(NSString *)key from:(NSString *)from real:(BOOL)real aspect:(float)aspect;
- (void)updateDisc;
- (void)updateLogoOf:(NSString *)track name:(NSString *)name;
- (void)drawName:(NSString *)name of:(SGVisualizerPicture *)picture ask:(BOOL)ask;
- (void)updatePhotoOf:(NSString *)key track:(NSString *)track;
- (void)step:(const SGVisualizerFrame *)frame dt:(double)dt;
- (BOOL)shown;
@end
