// The player's stem mixer: a column of LED faders, the keys under them and the words beside them.
//
//     SGRMixerFader      one stem's fader: the cap, the LED ladder and its meter, dragged by a finger
//     SGRMixerKey        a key under a fader, lit or not, drawn from an image the mixer picks
//     SGRMixerPan        the pan under a fader, which nothing else may take from it
//     SGRMixerLinkTarget the object that ticks a fader's meter from the mixer's display link
//     SGRMixerText       the mixer's words, in one place so they can be read or changed
//     SGRPlayerMixerContent the mixer as a player stage content: its view, its band and its close
//
// The audio it mixes is Sing's (Shared/Sing): the vocal fader is SGSingVocalLevel, and the
// instrumental is what the original is left as once the vocals are taken out
// (SGSingMixerProcess: out = original - (1 - gain) * vocals), so the two faders are one level seen
// from either end. Drums, bass and other would need a separator Spour does not have, and the mixer
// says so rather than drawing faders with no audio behind them.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "PlayerStage.h"

#pragma mark - the fader

@interface SGRMixerFader : UIView
@property (nonatomic) int stem;          // which stem, an index the mixer owns
@property (nonatomic) BOOL compact;      // a shorter fader, for a row of them
@property (nonatomic, copy) NSString *name;
@property (nonatomic) float value;       // 0...1, the fader's position
@property (nonatomic, readonly) BOOL audible;
@property (nonatomic, readonly) BOOL muted;
@property (nonatomic, readonly) BOOL dragging;
@property (nonatomic, copy) void (^changed)(float value);
// Called as a drag begins and ends, with the fader, so the mixer can light its keys.
@property (nonatomic, copy) void (^grabbed)(SGRMixerFader *fader);
- (double)yForValue:(float)value;
- (void)placeTravelTop:(double)top bottom:(double)bottom slotBottom:(double)slotBottom centreX:(double)x leds:(NSInteger)leds ys:(const double *)ys;
- (void)setAccent:(UIColor *)accent;
- (void)setValue:(float)value animated:(BOOL)animated;
- (void)setAudible:(BOOL)audible;
- (void)setMuted:(BOOL)muted;
// The meter: a level 0...1 shown for a moment, and whether it changed anything.
- (BOOL)meterPeak:(float)peak live:(BOOL)live dt:(double)dt now:(double)now;
- (BOOL)meterWave:(float)level;
- (void)meterOff;
- (void)describe;
@end

#pragma mark - the keys

@interface SGRMixerKey : UIControl
@property (nonatomic) BOOL lit;
@property (nonatomic, copy) UIImage *(^imageFor)(SGRMixerKey *key);
@property (nonatomic) UIEdgeInsets reach;   // how far around it a touch still counts
- (void)redraw;
@end

@interface SGRMixerPan : UIPanGestureRecognizer
@end

@interface SGRMixerLinkTarget : NSObject
@property (nonatomic, weak) UIView *owner;
- (void)tick:(CADisplayLink *)link;
@end

#pragma mark - the words

@interface SGRMixerText : NSObject
@property (nonatomic, copy) NSArray<NSString *> *names;
@property (nonatomic, copy) NSString *caption;
@property (nonatomic, copy) NSString *subcaption;
@property (nonatomic, copy) NSString *wellTitle;
@property (nonatomic, copy) NSString *wellBody;
@property (nonatomic, copy) NSString *wellSize;
@property (nonatomic, copy) NSString *wellStems;
@property (nonatomic, copy) NSString *mute;
@property (nonatomic, copy) NSString *solo;
@property (nonatomic, copy) NSString *reset;
@end

#pragma mark - the mixer as a stage content

@interface SGRPlayerMixerContent : NSObject <SGRPlayerStageContent>
// The player paused or resumed: the meters go dark while nothing plays (SGRPlayerStageWatcher,
// PlayerStageHost.x).
- (void)setPaused:(BOOL)paused;
@end
