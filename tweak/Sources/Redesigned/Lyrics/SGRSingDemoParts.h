// The two standalone parts of Sing's demo: the capsule that slides the demo's level, and the display
// link's target that ticks it. The demo view itself (SGRSingDemo), its fluid background and its player
// are not hosted yet (see 50-sing-port.md): the fluid subclasses SGRWarpView, which spour does not have,
// and the player needs separate vocals and instruments buffers.
#import <UIKit/UIKit.h>

@protocol SGRSingDemoTarget <NSObject>
- (void)tick:(CADisplayLink *)link;
@end

// A vertical capsule with a fill that rises to the level and a microphone glyph on it. Dragging sets
// the level with a haptic detent at each quarter; VoiceOver adjusts it in tenths.
@interface SGRSingDemoCapsule : UIView
@property (nonatomic, readonly) float level;   // 0...1
@property (nonatomic, copy) void (^changed)(float level);
- (void)setLevel:(float)level;
@end

// The demo's display link target: it forwards each tick to the demo, which is why it exists as an
// object of its own rather than a block.
@interface SGRSingDemoTicker : NSObject
@property (nonatomic, strong) id<SGRSingDemoTarget> target;
- (void)tick:(CADisplayLink *)link;
@end
