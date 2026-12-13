// The clip a game plays. Chroma played a piece of the song itself through the player; spour has no
// claim on the player's audio, so this plays the track's preview through an AVAudioPlayer of its
// own and reports the same events a pane listens for: started, waiting, tick, ended and quiet.
//
// A song with no preview URL is dry: every request answers quiet at once and the games that use
// audio fall back to their text. Nothing here pauses Spotify; the preview mixes over it.
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>
#import "Shared/Games/SGGames.h"

@class SGGameSong, SGGameClip;

@interface SGGameMusic : NSObject
- (instancetype)initWithContext:(NSString *)context;
@property (nonatomic, readonly) BOOL dry;
@property (nonatomic, readonly) BOOL gone;
@property (nonatomic, readonly) NSInteger goneWhy;
@property (nonatomic, copy) void (^started)(void);
@property (nonatomic, copy) void (^waiting)(void);
@property (nonatomic, copy) void (^tick)(double progress);
@property (nonatomic, copy) void (^ended)(void);
@property (nonatomic, copy) void (^quiet)(NSInteger why);
- (void)begin;
- (void)askSingOn;
- (BOOL)playClip:(SGGameClip *)clip from:(NSInteger)from until:(NSInteger)until voice:(BOOL)voice;
- (void)attempt;
- (void)jump;
- (void)pause;
- (void)end;
- (void)stopClip;
- (void)hold;
- (void)sound:(NSInteger)sound;
- (void)quiet:(NSInteger)why;
@end
