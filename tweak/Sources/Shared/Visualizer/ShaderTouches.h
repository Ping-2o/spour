// The touches a shader sees: four slots, each a finger with its point, where it went down and how it
// moved, so a shader can be pressed, dragged and pinched. The view feeds it from UIKit's touches and
// asks it for the uniform block it hands the GPU.
#import <UIKit/UIKit.h>

typedef struct {
    uint64_t touch;     // the touch's identity, from UIKit
    uint32_t ID;
    int32_t element;    // the shader element under it, -1 for none
    int32_t phase;      // 0 down, 1 moved, 2 up, 3 cancelled
    BOOL moved;
    CGPoint point, down, last;
    double downAt, upAt, lastAt;
    CGPoint velocity;
} SGShaderTouch;

typedef struct {
    float tapCount, downCount, upCount;
    int32_t tapElement;
    float newTaps, newDowns, newUps;
    int32_t downElement;
} SGShaderTouchCounts;

// The block `step:into:` fills: one row per slot (x, y, velocity x, velocity y when down), then the
// counts. The shader's own layout is its source's business; this is the mod's documented one.
typedef struct {
    float slots[4][4];
    float tap, down, up, pinch;
} SGShaderTouchUniforms;

@class SGShaderTouches;

@interface SGShaderTouches : NSObject
@property (nonatomic, weak) UIView *area;          // where the touches are, for their points
@property (nonatomic) BOOL uv;                     // hand over unit coordinates rather than points
@property (nonatomic, readonly) BOOL watching;
@property (nonatomic, copy) void (^touched)(SGShaderTouches *touches);   // a touch changed
@property (nonatomic, copy) int32_t (^elementAt)(CGPoint point);         // which element is there
@property (nonatomic, readonly) double lastTouch, lastDown;
- (instancetype)initWithView:(UIView *)view;
- (void)reset;
- (void)setWatching:(BOOL)watching;
- (SGShaderTouch *)slotOfKey:(uint64_t)key;
- (SGShaderTouch *)freeSlot;
// Feeds one touch event; NO when every slot is taken by another finger.
- (BOOL)apply:(int32_t)phase key:(uint64_t)key point:(CGPoint)point now:(double)now mayBegin:(BOOL)mayBegin;
- (void)evented:(double)now;
- (void)take:(id)recognizer;
- (void)injectID:(uint64_t)identifier point:(CGPoint)point phase:(int32_t)phase;
- (void)counts:(SGShaderTouchCounts *)counts;
- (void)handed;
- (BOOL)heldInside:(CGRect)rect;
// The point and size as the shader reads them: unit coordinates when `uv`, points otherwise.
- (CGPoint)place:(CGPoint)point size:(CGSize)size;
- (CGPoint)speed:(CGPoint)speed size:(CGSize)size;
- (void)step:(double)dt into:(SGShaderTouchUniforms *)uniforms;
@end
