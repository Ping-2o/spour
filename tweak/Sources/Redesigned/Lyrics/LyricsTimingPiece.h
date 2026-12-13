// The timing piece under a song's lyrics: what timing the lines have, a button to ask Spotify for its
// own again, and a switch for keeping it in step on its own. Chroma's piece also signs in, runs the
// alignment model over the audio and finishes the words into timing; those steps need the alignment
// model and its files, which the mod does not ship, so this is the part that works without them.
#import <UIKit/UIKit.h>

// Keep the timing in step by itself (SGKaraokeAskSpotifyForTiming when Spotify has finer timing).
#define SGRKeyLyricsAutoTiming @"spotifyglass.redesign.lyricsAutoTiming"

@interface SGRLyricsTimingPiece : UIView
@property (nonatomic, copy) NSString *trackID;
@property (nonatomic, weak) UIViewController *host;   // presents anything the piece has to say; not owned
- (void)refresh;
+ (CGFloat)height;
@end
