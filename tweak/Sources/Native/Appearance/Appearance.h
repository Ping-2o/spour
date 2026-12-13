// The native look's appearance: the AMOLED background (Amoled.x), the accent colour in place of
// Spotify's green (Accent.x), the soft top edge (EdgeEffect.x) and Repaint.x, which keeps what the
// native tweaks stripped transparent when Spotify repaints it. The switches are off until asked for.
#import <UIKit/UIKit.h>

#define SGKeyAmoled @"spotifyglass.amoled"
#define SGKeyAccent @"spotifyglass.accent"   // 0xRRGGBB; unset or negative keeps Spotify's own green
#define SGKeyAccentRecent @"spotifyglass.accent.recent"   // the last colours picked, newest first

UIColor *SGAccentColor(void);   // nil while Spotify's own green is kept
NSString *SGAccentLabel(void);  // "#RRGGBB", or the name of Spotify's own
void SGPickAccent(void);        // the system colour picker over the top of the app, stored on the way out

UIColor *SGAccentSpotifyGreen(void);
UIColor *SGAccentAppleMusicRed(void);
NSArray<UIColor *> *SGAccentRecentColors(void);
void SGAccentRemember(UIColor *color);

// The picker's row of colours and the page around the system colour picker.
@interface SGAccentSwatches : UIView
@property (nonatomic, copy) void (^picked)(NSInteger index);
- (void)showColors:(NSArray<UIColor *> *)colors selected:(NSInteger)selected;
@end

@interface SGAccentPickerPage : UIViewController <UIColorPickerViewControllerDelegate>
@property (nonatomic, copy) void (^completion)(UIColor *color);   // nil on cancel
@end

@class SGModRow;
NSArray<SGModRow *> *SGNativeAppearanceRows(void);   // AMOLED and the accent colour, for the Appearance card
