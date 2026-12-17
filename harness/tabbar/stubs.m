// What the harness does not compile: the accent hook (SGRAccent.x), the repaint hook (SGRRepaint.x), the
// tab bar's composition (Navbar.x) and Mod Settings. Spotify's order of tabs stays as the mock has it.
#import <UIKit/UIKit.h>
#import "Shared/Navigation/Links.h"

UIColor *SGRAccentColor(void) { return nil; }
__weak UIView *sgr_nowPlayingRoot = nil;
__weak UIView *sgr_nowPlayingCard = nil;
__weak UIView *sgr_lyricsPageRoot = nil;
__weak UIView *sgr_playlistRoot = nil;
__weak UIView *sgr_albumRoot = nil;
__weak UIView *sgr_artistRoot = nil;

void SGRComposeTabBar(UIView *tabBar) {}
void SGRLogTabBarRow(UIView *tabBar) {}
void SGOpenModSettings(UIView *source) {}
// The mini player lives in the now playing bar; the tab bar harness only checks where the bars sit.
void SGRMiniPlayerAttach(UIViewController *container, UIView *bar, UIView *card, CGRect frame) {}

// Shared/Navigation/Links.x: a tab's URI as a URL, without the hook that opens it.
NSURL *SGSpotifyURIFromText(NSString *text) {
    return [text hasPrefix:@"spotify:"] ? [NSURL URLWithString:text] : nil;
}
BOOL SGOpenSpotifyURI(NSURL *uri) { return NO; }

// The player state the bar's shader watches, the bar's refresh and the palette's green, without the
// hooks or the Settings framework that own them.
void SGAddPlayerStateObserver(id observer) {}
void SGRRefreshTabBar(void) {}
UIColor *SGGreen(void) { return [UIColor systemGreenColor]; }

// Shared/Player/PlayerState.x and Shared/Navigation/Links.x, without their hooks.
NSString *SGURIString(id uri) {
    if ([uri isKindOfClass:NSString.class]) return uri;
    if ([uri isKindOfClass:NSURL.class]) return ((NSURL *)uri).absoluteString;
    return nil;
}
SGLinkRoute SGSpotifyURIRoute(NSURL *uri, NSString **via) {
    if (via) *via = nil;
    return SGLinkRouteNone;
}

// Settings/SGPageStyle.m's palette and section header, and the player state, without the page stack.
UIColor *SGRed(void) { return [UIColor systemRedColor]; }
const CGFloat SGSectionHeaderHeight = 44;
UIView *SGSectionHeader(UITableView *table, NSString *title) { return nil; }
id SGPlayerState(void) { return nil; }

// The font store SGRTokens asks for its typefaces; the system's fonts stand in for the mod's.
@interface SGRFontStore : NSObject
+ (instancetype)shared;
- (UIFont *)fontOfSize:(CGFloat)size weight:(UIFontWeight)weight;
@end

@implementation SGRFontStore
+ (instancetype)shared {
    static SGRFontStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ store = [SGRFontStore new]; });
    return store;
}
- (UIFont *)fontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    return [UIFont systemFontOfSize:size weight:weight];
}
@end
