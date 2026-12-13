// The redesign's accent colour in place of Spotify's green (SGRAccent.x), chosen apart from the native
// look's and stored under its own key; unset is #37F200, negative keeps Spotify's own green.
#import <UIKit/UIKit.h>

#define SGRKeyAccent @"spotifyglass.redesign.accent"   // 0xRRGGBB
#define SGRKeyAccentAuto @"spotifyglass.redesign.accent.auto"      // accent follows the playing cover
#define SGRKeyAccentRecent @"spotifyglass.redesign.accent.recent"  // the last colours picked, newest first

UIColor *SGRAccentColor(void);   // nil while Spotify's own green is kept
NSString *SGRAccentLabel(void);  // "#RRGGBB", or the name of Spotify's own
void SGRPickAccent(void);        // the system colour picker over the top of the app, stored on the way out

// The swatches the picker offers before a colour of your own: Spotify's green, Apple Music's red and
// whatever covers were picked before.
UIColor *SGRAccentSpotifyGreen(void);
UIColor *SGRAccentAppleMusicRed(void);
NSArray<UIColor *> *SGRAccentRecentColors(void);
void SGRAccentRemember(UIColor *color);
BOOL SGRAccentAutoEnabled(void);
void SGRAccentSetAutoColor(UIColor *color);   // the cover's colour, while the auto switch is on

// Posted when the accent changed: a new track, a pick from the strip, or a colour from the cover.
extern NSNotificationName const SGRAccentChangedNotification;

// A strip of accent tiles (Spotify's green, Apple Music's red, the recents and the current colour),
// built on SGTileStrip; picking one stores it.
@interface SGRAccentStrip : UIView
@property (nonatomic, copy) void (^picked)(UIColor *color);
- (void)refresh;
@end

// The picker's row of colours: preset and recent swatches, with the picked one ringed.
@interface SGRAccentSwatches : UIView
@property (nonatomic, copy) void (^picked)(NSInteger index);
- (void)showColors:(NSArray<UIColor *> *)colors selected:(NSInteger)selected;
@end

// The accent picker: the swatches over the system colour picker, with Done and Cancel.
@interface SGRAccentPickerPage : UIViewController <UIColorPickerViewControllerDelegate>
@property (nonatomic, copy) NSString *pickTitle;
@property (nonatomic, strong) UIColor *startColor;
@property (nonatomic) BOOL withAlpha;
@property (nonatomic, copy) void (^completion)(UIColor *color);   // nil on cancel
@end

@class SGModRow;
NSArray<SGModRow *> *SGRAppearanceRows(void);   // the accent colour, for the Appearance card
