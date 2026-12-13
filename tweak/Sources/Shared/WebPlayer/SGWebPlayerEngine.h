// Web player: the native half of the page (WebPlayer.h). It owns the one WKWebView, serves the
// engine bundle over chroma-engine://local, carries the messages both ways (WebPlayerJS.h), keeps
// the live stream open, and pushes Spotify's state to the page.
//
// The page itself is the engine bundle served from chroma.pw/live, which is not in the binary this
// was ported from. So the local handler serves whatever is in
// Documents/spoti.pw/WebPlayer/ when the user put a bundle there, and a small built-in page
// otherwise, which draws the same state and answers the same messages: the port is complete on the
// native side and the page can be dropped in without a rebuild.
//
// Threading: main thread only, except SGWebPlayerHost and SGWebPlayerLink, which read the stored
// settings and may be called anywhere.
#import <WebKit/WebKit.h>
#import "WebPlayer.h"

@class SGWebLibrary;

@interface SGWebPlayerEngine : NSObject
@property (class, readonly) SGWebPlayerEngine *shared;
@property (nonatomic, readonly) WKWebView *webView;
@property (nonatomic, strong) SGWebLibrary *library;
@property (nonatomic, copy) NSString *link;
@property (nonatomic, readonly) BOOL running;

- (void)start;
- (void)stop;
- (void)sendState;
- (void)sendSettings;
- (void)sendLibrary;
- (void)sendCommand:(NSString *)name value:(id)value;
- (void)openStream;
- (void)closeStream;
@end
