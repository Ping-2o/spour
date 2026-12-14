// The redesign's navbar: the glass tab bar (TabBar.x) over Spotify's own, composed from its own list
// (Navbar.x, NavbarLayout.m), which the redesign keeps apart from the native look's: an ordered list of
// entries, each a dictionary. An entry with a URI is a tab of the mod's own; one without names
// one of Spotify's, by the label under its icon. No list at all is Spotify's order, all shown.
#import <UIKit/UIKit.h>

@class SGRBarLayout;

#define SGRKeyNavbar @"spotifyglass.redesign.navbar"
// Icons only on the glass bar. Off unless set; applies as soon as the bar lays out again.
#define SGRKeyNavbarHideLabels @"spotifyglass.redesign.navbar.hideLabels"
// Apple-style SF Symbols in place of Spotify's Encore glyphs.
#define SGRKeyNavbarSymbols @"spotifyglass.redesign.navbar.symbols"
// The last tab stands apart, at the trailing end of the row.
#define SGRKeyNavbarSeparateLast @"spotifyglass.redesign.navbar.separateLast"
// The fade under the bar, how strong it is, the blur behind it and how far it reaches under a page.
#define SGRKeyNavbarFade @"spotifyglass.redesign.navbar.fade"
#define SGRKeyNavbarFadeAmount @"spotifyglass.redesign.navbar.fadeAmount"
#define SGRKeyNavbarBlur @"spotifyglass.redesign.navbar.blur"
#define SGRKeyNavbarUnderHeight @"spotifyglass.redesign.navbar.underHeight"
// Tapping Search opens the keyboard with it.
#define SGRKeyNavbarSearchKeyboard @"spotifyglass.redesign.navbar.searchKeyboard"
// Tabs of the mod's own show their glyph alone.
#define SGRKeyCustomTabCompact @"spotifyglass.redesign.custom-tab.compact"
// What it was called before it took the redesign prefix; the tab bar moves it over.
#define SGRKeyCustomTabCompactWas @"spotifyglass.custom-tab.compact"
// The tab bar and its editor tint the icons with the accent colour.
#define SGRKeyTabTint @"spotifyglass.redesign.tab.tint"

extern NSString *const SGRNavbarID;      // NSString, the entry's identity
extern NSString *const SGRNavbarTitle;   // NSString, the name in the settings list and under the icon
extern NSString *const SGRNavbarURI;     // NSString, the mod's own tabs only: what a tap opens
extern NSString *const SGRNavbarIcon;    // NSString, an SPTEncoreIcon class method such as "podcasts"
extern NSString *const SGRNavbarHidden;  // NSNumber
extern NSString *const SGRNavbarSymbol;  // NSNumber, the icon is an SF Symbol's name, not Encore's
extern NSString *const SGRNavbarCompact; // NSNumber, this tab's label is hidden
extern NSString *const SGRNavbarRemoved; // NSNumber, the editor took the tab off the bar
NSArray<NSDictionary *> *SGRNavbarLayout(void);
// The list the Navbar page edits: the saved order first, then every tab of Spotify's it does not
// name, in Spotify's order. Entries for tabs Spotify no longer has drop out.
NSMutableArray<NSMutableDictionary *> *SGRNavbarEntries(void);
void SGRSetNavbarLayout(NSArray<NSDictionary *> *layout);
// Spotify's own tabs in Spotify's order, as Navbar.x last saw them on the bar.
NSArray<NSString *> *SGRNavbarStock(void);
void SGRSetNavbarStock(NSArray<NSString *> *stock);
// What a tab of the mod's own opens: its URI as typed or pasted, share links made spotify: URIs, and
// the URIs of presets that never opened (spotify:collection:playlists, up to 0.20) moved to the ones
// that replaced them, so a tab saved back then works without being added again.
NSURL *SGRNavbarTabURL(NSString *uri);
// The presets "Add a tab" offers: title, URI and glyph of pages Spotify's router opens.
NSArray<NSDictionary *> *SGRTabPresets(void);
// "spotifyglass.tab.%lu": per-tab choices by the tab's place in the row (a plist dictionary).
NSString *SGRTabKey(NSUInteger index);
NSDictionary *SGRTabPreferences(NSUInteger index);
// The bar's layout for the saved entries: one island with every shown tab, capsule in its row.
SGRBarLayout *SGRNavbarBarLayout(void);
void SGRSetTabPreferences(NSUInteger index, NSDictionary *preferences);

// Navbar.x, called from the tab bar's layout passes in TabBar.x.
void SGRComposeTabBar(UIView *tabBar);
void SGRLogTabBarRow(UIView *tabBar);
// Lays the bar out again after the Navbar page changes something, so it does not wait for a touch.
void SGRRefreshTabBar(void);

UIViewController *SGRNavbarSettingsPage(void);   // the tab editor, in Mod Settings
UIViewController *SGRNavbarEditorPage(void);     // the tab editor alone, for the welcome tour
