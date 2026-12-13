// The little waveform row: a plate, a track number, a title box, a row of bars that move with the
// music, an indicator for the playing one and a hider that fades it. The bars are plain CALayers, so
// the row costs no Metal; the ticker steps them from the display link and the player's state.
#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import "Shared/Player/PlayerState.h"

@interface SGRWave : NSObject
@property (nonatomic, strong) UIView *row;
@property (nonatomic, strong) UIView *indicator;
@property (nonatomic, strong) UIView *titleBox;
@property (nonatomic, strong) CALayer *number;
@property (nonatomic, strong) CALayer *plate;
@property (nonatomic, strong) CALayer *bars;
@property (nonatomic, copy) NSArray<CALayer *> *barLayers;
@property (nonatomic, strong) CALayer *hider;
@property (nonatomic) NSInteger mode;
@property (nonatomic) double scale;
@property (nonatomic) double tall;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *track;
// The mod's own: lays the row out in a width and moves the bars a step.
- (void)layoutInWidth:(CGFloat)width;
- (void)step:(double)time level:(float)level;
@end

// The display link's target. It has no ivars of its own: the row showing is the one last made, held
// weakly, and the player's state is read through SGPlayerState.
@interface SGRWaveTicker : NSObject <SGPlayerStateObserver>
- (void)tick:(CADisplayLink *)link;
- (void)playerStateDidChange:(SPTPlayerState *)state;
@end
