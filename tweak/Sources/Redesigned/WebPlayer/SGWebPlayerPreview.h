// Web player: a small phone drawn in Mod Settings, showing the page as it will look in a browser --
// the browser bar with the host and a lock, the link, and the page: artwork, title, artist, the line
// being sung with the next under it, the progress and the transport -- or, when the player is off,
// the page's own "isn't live" words. It is a drawing, not the real page: no web view is made here.
//
// Recovered from Chroma's SGWebPlayerPreview: a UIView adopting SGPinnedContent (spour has no such
// protocol), with _holder, _window, _bar, _url, _page, _live, _off, _lights, _lock, _host, _fill,
// _shade, _now, _track, _trackFill, _lyrics, _controls, _fluid, _art, _artFace, _title, _artist,
// _elapsed, _remaining, _sung, _singing, _past, _next, _transport, _corner, _lyricsMask, _sweep,
// _offTitle, _offText, _mark, _logo, _isLive, _controlled, _upNext, _paused, _asked, _readPending,
// _layout and _lyricsSize.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGWebPlayerPreview : UIView
// What the page draws, read from Mod Settings (SGWebPlayerLayout, SGWebPlayerLyricsSize, ...).
@property (nonatomic) NSInteger layout;
@property (nonatomic) NSInteger lyricsSize;
// NO while the web player is off: the phone shows the off page.
- (void)showState:(BOOL)live;
// An image for the artwork, or nil for the initial of the title.
- (void)showCover:(UIImage *)cover;
// Reads the snapshot again, coalescing calls made in the same run loop turn.
- (void)readSoon;
// Whether the page is drawn live.
- (BOOL)readLook;
// Starts and stops the light moving over the lyrics.
- (void)turn;
- (void)pauseTurning:(BOOL)paused;
- (void)setPinnedPaused:(BOOL)paused;
@end
