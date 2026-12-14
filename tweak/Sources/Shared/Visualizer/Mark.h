// The mark: the mod's own small Metal drawing, and the glass one that leans with the phone.
//
//     SGMarkRenderer        the mark's pipeline, drawn into any target
//     SGMarkView            a view whose layer is the Metal layer, with an arrival
//     SGMarkTicker          the display link's target for it
//     SGGlassMarkRenderer   the glass mark's pipeline, from a base and a shape image
//     SGGlassMarkCanvas     the Metal layer the glass mark draws into
//     SGGlassMarkView       the glass mark, leaning with the tilt and rippling on a tap
//     SGGlassMarkTicker     the display link's target for it
//
// Chroma's mark shaders are files it ships; the programs here are the mod's documented defaults.
#import <UIKit/UIKit.h>
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <simd/simd.h>

// What a mark draw is given. The two renderers share it.
typedef struct {
    simd_float2 size;
    float time;
    float strength;
    simd_float4 tilt;
    float lamp;
    float seeThrough;
    float pad0, pad1;
} SGMarkUniforms;

@interface SGMarkRenderer : NSObject
@property (nonatomic, readonly) BOOL ready;
- (instancetype)initWithDevice:(id<MTLDevice>)device done:(void (^)(BOOL ready))done;
- (void)encodeAtTime:(float)time tilt:(simd_float4)tilt center:(CGPoint)center width:(float)width
             target:(id<MTLTexture>)target buffer:(id<MTLCommandBuffer>)buffer;
@end

@interface SGMarkTicker : NSObject
@property (nonatomic, strong) id view;
- (void)tick:(CADisplayLink *)link;
@end

@interface SGMarkView : UIView
@property (nonatomic, copy) void (^landed)(void);
- (void)play;
- (void)skip;
- (void)settleInto:(id)sender;
- (void)arriveIn:(id)sender;
- (void)tellLanded;
- (simd_float4)tiltAt:(float)time;
- (void)tick;
@end

@interface SGGlassMarkRenderer : NSObject
@property (nonatomic) float strength, leanGain, shiftGain, limit, lamp, tapTime;
@property (nonatomic) BOOL spot, sparkle, seeThrough;
@property (nonatomic) CGRect frame;
@property (nonatomic) simd_float2 tap;   // where the last tap was, picture heights from the middle
- (instancetype)initWithDevice:(id<MTLDevice>)device base:(CGImageRef)base shape:(CGImageRef)shape;
- (void)encodeAtTime:(float)time tilt:(simd_float4)tilt clear:(BOOL)clear
              target:(id<MTLTexture>)target buffer:(id<MTLCommandBuffer>)buffer;
@end

@interface SGGlassMarkCanvas : UIView
@end

@interface SGGlassMarkTicker : NSObject
@property (nonatomic, strong) id view;
- (void)tick:(CADisplayLink *)link;
@end

@interface SGGlassMarkView : UIView
@property (nonatomic, strong) UIImage *image;
@property (nonatomic) float tiltGain, tiltLimit, leanGain, shiftGain, turn, lamp;
@property (nonatomic) BOOL spot, sparkle, seeThrough, rippleOnTap;
@property (nonatomic) double bleed;
- (instancetype)initWithFrame:(CGRect)frame base:(CGImageRef)base shape:(CGImageRef)shape strength:(float)strength fps:(float)fps;
- (void)setRippleOnTap:(BOOL)on;
- (void)tapped:(id)sender;
- (void)takeRenderer:(SGGlassMarkRenderer *)renderer;
- (void)lean:(double)dt;
- (void)tick;
- (void)timed:(double)time;
@end
