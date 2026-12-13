// The object the player's own controls drive. 9.2.8 no longer exposes
// SPTNowPlayingPlaybackControllerImplementation to ObjC: the same controls live on Now Playing's
// StatefulPlayerImplementation, which is what this header names now.
#import <Foundation/Foundation.h>
#import "SPTPlayer.h"

@interface _TtC23NowPlaying_PlatformImpl28StatefulPlayerImplementation : NSObject
@property (nonatomic, readonly) SPTPlayerState *playerState;
@property (nonatomic, readonly) SPTPlayerRestrictions *restrictions;
@property (nonatomic, readonly, getter=isPaused) BOOL paused;
@property (nonatomic, readonly, getter=isShufflingContext) BOOL shufflingContext;
- (void)setIsPaused:(BOOL)paused;
- (void)setIsShufflingContext:(BOOL)shuffling;
- (void)seekRelativeToCurrentPositionBy:(double)delta;
- (void)skipToNextTrackTimes:(long long)times whileDragging:(BOOL)dragging;
- (void)skipToPreviousTrackTimes:(long long)times whileDragging:(BOOL)dragging;
- (void)setOptions:(SPTPlayerOptions *)options;
@end
