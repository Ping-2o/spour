// Chroma's logo shaders, drawn for the redesign's logos.
//
// The 34 logo shaders travel in the tweak's bundle (Resources/Chroma/Shaders) and are resolved by
// name through SGShaderCatalog, which reads the manifest, hands out each source and compiles it on
// the shared Metal device. This file adds what the catalog does not: the logo entries as presets,
// the parameter/text/image inputs a shader's manifest declares, and a small renderer that draws one
// logo through Chroma's own chromaVertex/chromaFragment with the logo texture at slot 10.
//
// Everything here is main thread only (the layer, the textures and the drawable).
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import "SGRLogoKit.h"

@class SGShaderParam, SGShaderText, SGShaderImage;

// The catalog's logo entries as presets, in the manifest's order. Their identifier is the shader
// name ("LogoSparkle"), their title the manifest display name ("Sparkle").
@interface SGLogoShaderPreset (SGRCatalog)
+ (NSArray<SGLogoShaderPreset *> *)catalogPresets;
@end

// One logo shader, compiled and drawable. initWithShader: resolves the name through the catalog;
// initWithSource: compiles an own shader's source on the catalog's device without caching it. When
// prepare fails, ready is NO and lastError says why (the catalog's own lastError for a named one).
@interface SGRLogoShaderRenderer : NSObject
@property (nonatomic, copy, readonly) NSString *shader;
@property (nonatomic, copy, readonly) NSString *lastError;
@property (nonatomic, readonly) BOOL ready;
@property (nonatomic, readonly) NSArray<SGShaderParam *> *params;
@property (nonatomic, readonly) NSArray<SGShaderText *> *texts;
@property (nonatomic, readonly) NSArray<SGShaderImage *> *images;
@property (nonatomic, copy) NSDictionary *values;   // parameter values by identifier
@property (nonatomic, strong) UIColor *accent;

- (instancetype)initWithShader:(NSString *)shader logo:(UIImage *)logo;
- (instancetype)initWithSource:(NSString *)source manifest:(NSDictionary *)manifest logo:(UIImage *)logo;
- (void)setLogo:(UIImage *)logo;
- (void)drawAtTime:(double)time inLayer:(CAMetalLayer *)layer;
@end
