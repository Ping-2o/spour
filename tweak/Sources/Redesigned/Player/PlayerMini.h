// The redesign's inline player: the mini player that sits on the now playing bar, the chrome around
// it, and the settings row that describes what it replaces.
//
//     SGRMiniPlayer          the capsule: cover, title and artist, transport, shuffle, repeat,
//                            lyrics and queue, a sideways swipe to skip and a pull to open the player
//     SGRPlayerGrabber       the bar at the top of the player sheet that closes it
//     SGRPlayerTopMore       the ⋯ at the top right of the mini player
//     SGRPlayerSpotifyTopRow the row that says whether Spotify's bar or the mini player is showing
//
// The mini player is the mod's own, so its buttons send the player commands directly
// (Headers/SPTPlayer.h) and it follows state through Shared/Player/PlayerState.h. It replaces what
// Spotify's now playing bar draws, not the bar itself: the bar's glass stays, and the player still
// opens the way Spotify opens it. Off until asked for.
//
// The track's video is not in the mini player: nothing in Spour reads a track's video file (the Canvas
// clip is the lock screen's own), so a video layer here would wait on a source that does not exist.
// The title scrolls instead of truncating (SGRMarqueeLabel), the like button asks Spotify's player for
// a like command if it has one, and a sideways swipe brings the next song's card in.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

// Off until asked for: Spotify's own now playing bar is left alone.
#define SGRKeyMiniPlayer @"spotifyglass.redesign.player.miniPlayer"
// On until switched off: dragging the mini player up opens the player.
#define SGRKeyDragOpen @"spotifyglass.redesign.player.dragOpen"
// Which artists the mini player names: 0 the main one, 1 every one, 2 none (SGRMiniArtists).
#define SGRKeyMiniArtists @"spotifyglass.redesign.player.miniArtists"
// Off until asked for: the cover is drawn square instead of the player's rounded corner.
#define SGRKeyMiniSquareArtwork @"spotifyglass.redesign.player.miniSquareArtwork"
// Which buttons the mini player shows, as an SGRMiniControl bitmask (PlayerAdjust.m writes it).
#define SGRKeyMiniControls @"spotifyglass.redesign.player.miniControls"

BOOL SGRMiniPlayerEnabled(void);
BOOL SGRDragOpenEnabled(void);

typedef NS_OPTIONS(NSInteger, SGRMiniControl) {
    SGRMiniControlTransport = 1 << 0,
    SGRMiniControlShuffleRepeat = 1 << 1,
    SGRMiniControlLyrics = 1 << 2,
    SGRMiniControlQueue = 1 << 3,
    SGRMiniControlLike = 1 << 4,
};

// A label that scrolls its text sideways when it is longer than the room it is given, and stays still
// when it fits. Two copies of the text run past each other, so the loop has no jump.
@interface SGRMarqueeLabel : UIView
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *textColor;
@property (nonatomic) CGFloat gap;    // between the end of the text and the copy, 32
@property (nonatomic) CGFloat speed;  // points a second, 24
@end

@interface SGRMiniPlayer : UIView
@property (nonatomic, readonly) UIImageView *artworkView;
// Which buttons the capsule shows; read from the settings when it is put in a window.
@property (nonatomic) SGRMiniControl controls;
// Called by a tap on the capsule: opens the player.
@property (nonatomic, copy) void (^onOpen)(void);
- (void)readSettings;
- (BOOL)isInline;
// The player opening: the capsule shrinks and fades as far as the finger has pulled, 0 putting it back.
- (void)pull:(CGFloat)distance width:(CGFloat)width;
@end

@interface SGRPlayerGrabber : UIControl
// Called by a tap or a VoiceOver activation.
@property (nonatomic, copy) void (^onClose)(void);
@end

@interface SGRPlayerTopMore : UIView
@property (nonatomic, copy) void (^onTap)(void);
@end

// A section's first row: the subtitle says which bar is showing, so the section reads as one answer.
@interface SGRPlayerSpotifyTopRow : SGModRow
@end

// Puts the mini player over the now playing bar's card while the setting is on, and takes it away when
// it is off, hiding the card's own content under it. Called on every layout pass of the bar.
void SGRMiniPlayerAttach(UIViewController *container, UIView *bar, UIView *card, CGRect frame);
