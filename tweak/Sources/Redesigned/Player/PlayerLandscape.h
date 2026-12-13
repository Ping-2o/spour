// The landscape player's pieces: the clip layer, the scrubber and the touch watcher.
//
//     SGRLandscapeClipView      a view whose layer is an AVPlayerLayer, for the landscape cover's clip
//     SGRLandscapeScrubber      the progress control: a track, a fill and a pan that seeks
//     SGRLandscapeTouchWatcher  a gesture that only reports a touch, so the page can bring its
//                               controls back without taking the touch from anything else
//
// SGRLandscapePlayerPage (the page that arranges the landscape cover, controls and lyrics) is not
// here: the redesign already has a landscape lyrics layout in PlayerLyrics.x
// (SGRLandscapeLyricsController, SGRKeyLandscapeLyrics), and a second landscape page has to merge
// with it rather than sit beside it. That merge is a session of its own.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@class AVPlayerLayer;

@interface SGRLandscapeClipView : UIView
@property (nonatomic, readonly) AVPlayerLayer *playerLayer;
@end

@interface SGRLandscapeScrubber : UIControl
@property (nonatomic) double duration;
@property (nonatomic) double position;
@property (nonatomic) double track;      // the track's length, the scale the fill uses
@property (nonatomic, readonly) BOOL scrubbing;
@property (nonatomic, copy) void (^onMove)(double position);
@property (nonatomic, copy) void (^onSeek)(double position);
@end

@interface SGRLandscapeTouchWatcher : UIGestureRecognizer
@property (nonatomic, copy) void (^touched)(void);
@end
