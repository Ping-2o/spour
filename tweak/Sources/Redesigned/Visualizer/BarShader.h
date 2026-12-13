// The shader that draws around the tab bar: three stacked shader views (behind the glass, in it and in
// front), fed the bar's pieces and the moment it is in, and the keys that turn it on. The tab bar
// itself is another slice's; this side only answers what the bar asks of it, so the source protocol
// is forward-declared rather than imported, and nothing here reaches into the bar's own classes.
#import <UIKit/UIKit.h>
#import "Shared/Visualizer/VisualizerView.h"
#import "VisualizerKeys.h"
#import "Shared/Player/PlayerState.h"

@protocol SGRBarShaderSource;

// One lit piece of the bar: a tab, the island or the overflow, in the view's coordinates.
typedef struct {
    CGRect rect;
    double radius;
    float visible;
    float on;
} SGRBarPiece;

// What the bar is doing: whether it is contracted, morphing, how many tabs and islands it has, which
// tab is lit, and whether a track is playing and liked.
typedef struct {
    float contracted, handOff, shown, morphTarget;
    NSInteger tabCount, islandCount, litTab;
    BOOL hasTrack, liked;
} SGRBarMoment;

// The block a bar shader is composed from: a count, the time, the level, the morph and eight rows of
// eighty-five floats for a shader's own uniforms. The binary's layout is opaque; this is the mod's.
typedef struct {
    int32_t count;
    float time, level, morph;
    float rows[8][85];
} SGRBarBlock;

@interface SGRBarShader : NSObject <SGPlayerStateObserver>
@property (nonatomic, copy, readonly) NSString *identifier;
@property (nonatomic, readonly) NSUInteger layers;
@property (nonatomic, readonly) UIView *behindView;
@property (nonatomic, readonly) UIView *glassView;
@property (nonatomic, readonly) UIView *frontView;
@property (nonatomic, readonly) BOOL shows;
@property (nonatomic, readonly) BOOL resting;
@property (nonatomic, readonly) BOOL covered;
@property (nonatomic, readonly) BOOL preview;
@property (nonatomic, strong) UIImage *cover;
@property (nonatomic, readonly) BOOL hostTouchesOnly;
@property (nonatomic, copy) void (^becameReady)(void);
- (instancetype)initWithSource:(id<SGRBarShaderSource>)source identifier:(NSString *)identifier;
- (void)setCover:(UIImage *)cover;
- (void)setPreviewDemo:(BOOL)demo;
- (void)setPreview:(BOOL)preview;
- (void)setBecameReady:(void (^)(void))block;
- (void)accentChanged;
- (void)powerChanged;
- (void)placeInHost:(UIView *)host barTop:(double)barTop;
- (void)noteTabFrom:(NSInteger)from to:(NSInteger)to;
- (void)wakeForEvent;
- (void)eventEnded;
- (void)notePress:(NSInteger)element down:(BOOL)down;
- (void)playerStateDidChange:(SPTPlayerState *)state;
- (void)wake;
- (void)stand;
- (void)setShows:(BOOL)shows;
- (void)setResting:(BOOL)resting;
- (void)setCovered:(BOOL)covered;
- (void)update;
- (void)fill:(SGRBarPiece *)pieces in:(id)context;
- (void)fillBlock:(SGRBarBlock *)block in:(id)context;
- (void)setHostTouchesOnly:(BOOL)only;
+ (instancetype)shaderWithSource:(id<SGRBarShaderSource>)source identifier:(NSString *)identifier;
@end
