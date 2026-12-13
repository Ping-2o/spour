// The redesign's ambient mixer: the stage, the scenes, the sounds, the sleep timer and the music
// strip, as one sheet. It is the same view wherever it opens from (its own page, the player's ⋯
// menu, the bar's card, Home's card), and the host only decides how much room it leaves around it.
//
// The view reads nothing off Spotify's screens: it asks SGAmbient for the mix and tells it what a
// finger did, so it works over the player as well as from Mod Settings. Its glass is the Kit's, and
// where glass cannot draw, its solid fill.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Shared/Ambient/SGAmbient.h"

@interface SGRAmbientView : UIView
@property (nonatomic) SGAmbientHost host;
@property (nonatomic, copy) void (^close)(void);
@property (nonatomic) BOOL leavesRoomForSwitch;
@property (nonatomic, readonly) BOOL showing;
@property (nonatomic, readonly, getter=isMixing) BOOL mixing;
- (instancetype)initWithHost:(SGAmbientHost)host;
- (void)setShowing:(BOOL)showing;
- (void)setMixing:(BOOL)mixing animated:(BOOL)animated;
- (void)refresh;
@end

@interface SGRAmbientSheet : UIViewController
@property (nonatomic, copy) void (^onClose)(void);
- (instancetype)initWithHost:(SGAmbientHost)host;
@end

// Opens the mixer over whatever is on screen. The setting that asks for it decides the host.
void SGRAmbientPresent(SGAmbientHost host);
