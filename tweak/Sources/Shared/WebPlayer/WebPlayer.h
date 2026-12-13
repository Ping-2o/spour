// Web player: what is playing, with its lyrics and animated artwork, in a browser the user shares a
// link with, and optionally letting that browser control playback. The native half is a WKWebView
// hosting the page, the session that keeps it in step with Spotify, and the card of Mod Settings
// that shows the link.
//
// The page itself is served from chroma.pw/live and drawn by the engine bundle, which is not in the
// binary this was ported from: what the native side sends it, and what it sends back, is the contract
// written down in WebPlayerJS.h. Anything crossing the network is sealed with SGWebPlayerCrypto.
//
// Threading: the settings are read anywhere; the engine and the snapshot are main thread only.
#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

#define SGKeyWebPlayer @"spotifyglass.webPlayer"
#define SGKeyWebPlayerAccess @"spotifyglass.webPlayer.access"
#define SGKeyWebPlayerControl @"spotifyglass.webPlayer.control"
#define SGKeyWebPlayerLayout @"spotifyglass.webPlayer.layout"
#define SGKeyWebPlayerLyricsSize @"spotifyglass.webPlayer.lyricsSize"
#define SGKeyWebPlayerUpNext @"spotifyglass.webPlayer.upNext"
#define SGKeyWebPlayerBackground @"spotifyglass.webPlayer.background"
#define SGKeyWebPlayerShader @"spotifyglass.webPlayer.shader"
#define SGKeyWebPlayerShuffle @"spotifyglass.webPlayer.shuffle"
#define SGKeyWebPlayerShuffleFrom @"spotifyglass.webPlayer.shuffleFrom"

// Posted on the main thread when the session, the link or a setting the page draws changed, and on
// each player report (the beat) while the page follows the player.
extern NSNotificationName const SGWebPlayerDidChangeNotification;
extern NSNotificationName const SGWebPlayerBeatNotification;

// Who can open the page, and who can control playback from it. Stored as the index into these lists.
typedef NS_ENUM(NSInteger, SGWebAccess) {
    SGWebAccessAnyone = 0,
    SGWebAccessOnlyMe,
    SGWebAccessNobody,
};
// What the preview shows beside the artwork: the cover, the lyrics, or both.
typedef NS_ENUM(NSInteger, SGWebLayout) {
    SGWebLayoutArtwork = 0,
    SGWebLayoutLyrics,
    SGWebLayoutSideBySide,
};
typedef NS_ENUM(NSInteger, SGWebLyricsSize) {
    SGWebLyricsSizeSmall = 0,
    SGWebLyricsSizeMedium,
    SGWebLyricsSizeLarge,
};
// The page's background: the artwork, or the Visualizer shader.
typedef NS_ENUM(NSInteger, SGWebBackground) {
    SGWebBackgroundArtwork = 0,
    SGWebBackgroundVisualizer,
};

SGWebAccess SGWebPlayerAccess(void);
SGWebAccess SGWebPlayerControl(void);
SGWebLayout SGWebPlayerLayout(void);
SGWebLyricsSize SGWebPlayerLyricsSize(void);
SGWebBackground SGWebPlayerBackground(void);

// The link the page is opened with, kept across launches, and a fresh one when it has none yet. The
// page's id is the part after "#" and is all a browser needs; SGWebPlayerSetLink takes a whole link.
NSString *SGWebPlayerLink(void);
void SGWebPlayerSetLink(NSString *link);
// Drops the old link and makes a new one: everyone watching the old page loses it.
NSString *SGWebPlayerNewLink(void);
// The host shown in the preview's browser bar, from the link.
NSString *SGWebPlayerHost(void);

// The 16-byte secret of the session, made once and kept: what seals everything the page and the
// native side exchange. nil when the keychain copy could not be read or written.
NSData *SGWebPlayerSecret(void);
void SGWebPlayerForgetSecret(void);

// The identifier the page shows without the secret: a hash of it, so a browser can name the session
// while it can never derive the key back. See SGWebPlayerCrypto.liveIdentifier.
NSString *SGWebPlayerLiveIdentifier(void);

// The native half of the page. Starting it builds the web view lazily and loads the link; stopping it
// closes the page and its stream. Both are no-ops when the master switch is off.
void SGWebPlayerStart(void);
void SGWebPlayerStop(void);
BOOL SGWebPlayerRunning(void);
// Pushes the current snapshot to the page, if it is running.
void SGWebPlayerSendState(void);
// The web view the page is drawn in, for a preview or a sheet to show; nil until started.
WKWebView *SGWebPlayerWebView(void);

// The crypto shared by the native side and the page, in SGWebPlayerCrypto.swift. Every method takes
// and gives Foundation types so the page's JavaScript can mirror it:
//   key = SHA256("chroma-live-key:" + secret)
//   aad = "chroma-live:" + base64URL(SHA256("chroma-live:" + secret)[0..12]) + ":" + kind
//   seal = base64URL(AES.GCM.seal(data, key, random nonce, aad).combined)
//   liveIdentifier = base64URL(SHA256("chroma-live-id:" + data)[0..12])
@interface SGWebPlayerCrypto : NSObject
+ (NSData *)randomSecret;
+ (NSString *)base64URL:(NSData *)data;
+ (NSString *)liveIdentifier:(NSData *)data;
+ (NSString *)sealData:(NSData *)data secret:(NSData *)secret kind:(NSString *)kind;
+ (NSData *)openBlob:(NSString *)blob secret:(NSData *)secret kind:(NSString *)kind;
@end
