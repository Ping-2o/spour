// The pieces a shader is made of, as the store describes them: a parameter it exposes, a line of
// text it draws, an image it samples and the slot that image lives in, and the health of the shader
// as it draws. They are plain values; the view and the picker own the Metal.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

@class UIColor;

// Chroma's parameter types are opaque numbers in the binary; these are the mod's own names for the
// kinds of control a shader's manifest can ask for.
// "#RRGGBB", "#RRGGBBAA" or the same without the hash; nil when it is not a colour.
UIColor *SGShaderColorFromString(NSString *string);

typedef NS_ENUM(NSInteger, SGShaderParamType) {
    SGShaderParamTypeNumber = 0,
    SGShaderParamTypeToggle,
    SGShaderParamTypeColor,
    SGShaderParamTypeChoice,
    SGShaderParamTypeText,
};

@interface SGShaderParam : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *label;
@property (nonatomic) SGShaderParamType type;
@property (nonatomic) double minimum, maximum, step;
@property (nonatomic, copy) NSArray *options;
@property (nonatomic, strong) id defaultValue;
@property (nonatomic) NSUInteger slot;
@property (nonatomic, copy) NSString *group;
+ (instancetype)paramWithDictionary:(NSDictionary *)dictionary;
// The value to use for `stored`: the stored one when it fits the parameter, the default otherwise.
- (id)valueForStored:(id)stored;
@end

@interface SGShaderText : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *pattern;
@property (nonatomic, copy) NSString *font;
@property (nonatomic) double size, weight, maxWidth;
@property (nonatomic) NSUInteger slot;
+ (instancetype)textWithDictionary:(NSDictionary *)dictionary;
@end

@interface SGShaderImage : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *sha256;
@property (nonatomic) NSUInteger slot, width, height, bytes;
@property (nonatomic) BOOL mips;
@property (nonatomic, copy) NSString *problem;   // why the image cannot be used, nil when it can
+ (instancetype)imageWithDictionary:(NSDictionary *)dictionary;
@end

// One slot of an image set: the image asked for, the texture that arrived, and how far it has faded
// in. `asks` counts the loads started for it, so a late arrival can be told from a current one.
@interface SGShaderImageSlot : NSObject
@property (nonatomic, strong) SGShaderImage *image;
@property (nonatomic, strong) id<MTLTexture> texture;
@property (nonatomic) float ready;
@property (nonatomic) NSUInteger asks;
@property (nonatomic) BOOL loading, failed;
@end

// How a shader is drawing: the GPU time of the frames, the slowest of them, when it last drew and
// last failed, and the report the player can send. `code` is the mod's own reason for a slowdown.
@interface SGShaderHealth : NSObject
@property (nonatomic) double gpuMilliseconds, slowestMilliseconds;
@property (nonatomic, strong) NSDate *drawn, *failed;
@property (nonatomic) BOOL slowed;
@property (nonatomic) NSInteger code;
@property (nonatomic, copy) NSDictionary *report;
@property (nonatomic, copy) NSDictionary *slowdown;
- (NSString *)error;
@end
