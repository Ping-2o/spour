// The sheet behind a song's lyrics: where they came from, how finely they are timed and how many lines
// there are, and the offset that shifts them against the song. Chroma's sheet also aligns a source
// against the audio with its ML follower, which this build does not have yet, so the alignment bar is
// not here; the offset does the same job by hand. Opened from "Source & timing" on the Adjust lyrics
// page (LyricsAdjustPage.m).
#import <UIKit/UIKit.h>

@interface SGRLyricsSourcesSheet : UIViewController
@property (nonatomic, copy, readonly) NSString *trackID;
- (instancetype)initWithTrack:(NSString *)trackID;
@end
