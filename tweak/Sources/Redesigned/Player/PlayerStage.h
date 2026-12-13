// The player's stage: the cover that changes with the song, and the views a stage hosts.
//
//     SGRPlayerChangeCard   one song's cover: the picture, or the track's video when it has one
//     SGRPlayerChangeStage  the card leaving and the card coming in, and the ones already gone
//     SGRPlayerChangeSwipe  the sideways swipe that drags the next song in
//     SGRPlayerChangeTicker the display link that keeps a card's video ticking
//     SGRPlayerStageOverlay the overlay over a stage: a thumbnail that brings the stage forward
//     SGRPlayerStageThumb   that thumbnail, a control with a view of the stage's face in it
//     SGRPlayerWideStage    the wide stage: the lyrics, with an empty line while there are none
//
// A stage content is what the player's stage puts in the middle: the lyrics, the queue or the
// mixer. They all answer the same calls, so the stage need not know which one it holds.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@class AVPlayer;

// On until switched off: the thumbnail over the player's cover that opens the wide stage, and a long
// press on it that opens the mixer (PlayerStageHost.x).
#define SGRKeyStageThumb @"spotifyglass.redesign.player.stageThumb"

@protocol SGRPlayerStageContent <NSObject>
@property (nonatomic, readonly) UIView *view;
// The room the stage's controls leave it, as insets from its edges.
- (void)setBand:(UIEdgeInsets)band duration:(NSTimeInterval)duration;
// The stage's controls came back or went away; a content that wants the whole stage says so.
- (void)setControlsAway:(BOOL)away;
- (BOOL)holdsControls;
- (BOOL)hidesWhenIdle;
- (void)stageWillClose;
@end

#pragma mark - the cover that changes

@interface SGRPlayerChangeCard : UIView
@property (nonatomic, copy) NSString *uri;   // the track the card was made for
@property (nonatomic, readonly) BOOL hasPicture;
- (void)setPicture:(UIImage *)picture;
// The track's video: a card shares the player the stage already has, or plays its own file.
- (void)sharePlayer:(AVPlayer *)player;
- (BOOL)tickVideo;          // YES while the video is still coming
- (void)showVideoAtOnce;
// Lays the card at a frame, its picture scaled by `scale` inside it.
- (void)layAt:(CGRect)frame scale:(CGFloat)scale;
- (void)setPaused:(BOOL)paused;
- (void)stop;
@end

@interface SGRPlayerChangeStage : UIView
@property (nonatomic, strong) SGRPlayerChangeCard *leaving;
@property (nonatomic, strong) SGRPlayerChangeCard *coming;
@property (nonatomic, strong) NSMutableArray<SGRPlayerChangeCard *> *gone;
// Drags the coming card in from `direction` (-1 left, 1 right) as far as `fraction` (0...1), the
// leaving card going the other way; 0 puts the leaving card back.
- (void)showFraction:(CGFloat)fraction direction:(CGFloat)direction;
// 1 finishes the change, 0 puts everything back.
- (void)settleFraction:(CGFloat)fraction;
// Pauses or resumes the cards' video (SGRPlayerStageWatcher, PlayerStageHost.x).
- (void)setPaused:(BOOL)paused;
@end

@interface SGRPlayerChangeSwipe : NSObject
@property (nonatomic, weak) SGRPlayerChangeStage *stage;
- (void)panned:(UIPanGestureRecognizer *)pan;
@end

@interface SGRPlayerChangeTicker : NSObject
@property (nonatomic, weak) SGRPlayerChangeStage *stage;
- (void)tick:(CADisplayLink *)link;
@end

#pragma mark - the overlay and the wide stage

@interface SGRPlayerStageThumb : UIControl
@property (nonatomic, readonly) UIView *face;
@property (nonatomic, copy) void (^onTap)(void);
@end

@interface SGRPlayerStageOverlay : UIView
@property (nonatomic, readonly) SGRPlayerStageThumb *thumb;
@property (nonatomic, readonly) UIImageView *cover;
@property (nonatomic, weak) UIView *stage;
@end

@interface SGRPlayerWideStage : UIView
@property (nonatomic, readonly) UIView *box;
@property (nonatomic, readonly) UIView *lyrics;
@property (nonatomic, readonly) UILabel *empty;
@end

// The face of a card: a rounded surface with a soft top-to-bottom light, used behind the mini
// player's peek card.
@interface SGRPlayerCardFace : UIView
@end

// A view that takes no touch itself, so whatever is under it gets the finger.
@interface SGRPlayerPassThrough : UIView
@end

// The same, but what it holds keeps its touches: the lyrics take a tap, the rest of the stage does not.
@interface SGRPlayerLyricsPassThrough : UIView
@end
