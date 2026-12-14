// Themes, the redesign's: a theme is the colours and page backgrounds a page draws with, kept as
// JSON so it can be saved, shared and read back.
//
// Chroma's theme library lives on chroma.pw. Spour has no such backend: the library is the array in
// NSUserDefaults under SGRKeyThemesLibrary, the chosen theme is SGRKeyTheme, and a service would plug
// into SGRSetLookServiceHandler() (SGRLookKit.h). No network call is made here.
//
// Threading: the models are safe anywhere; the strips and previews are main thread only.
#import <UIKit/UIKit.h>

#define SGRKeyTheme @"spotifyglass.redesign.theme"
#define SGRKeyThemesLab @"spotifyglass.redesign.themes.lab"
#define SGRKeyThemesLibrary @"spotifyglass.redesign.themes.library"
#define SGRKeyPalette @"spotifyglass.redesign.palette"
#define SGRKeyPageLooks @"spotifyglass.redesign.pagelooks"
// The two palette switches a page reads are SGRPalette.h's: SGRKeyPaletteList and SGRKeyPalettePlaying.

// Posted when the chosen theme or the library changes.
extern NSNotificationName const SGRThemeChangedNotification;

// A theme: its id and name, the look it was made for, the accent it takes, and the seeds and
// overrides for the page colours. `pageBackground` is Chroma's SGRPageBackground, which this build
// does not have, so it is whatever JSON-able value was stored (a dictionary, a colour string or nil).
@interface SGRTheme : NSObject <NSCopying>
@property (nonatomic, copy) NSString *themeID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic) NSInteger appearance;
@property (nonatomic, copy) NSString *basedOn;
@property (nonatomic) NSInteger accentSource;
@property (nonatomic, strong) NSNumber *ambient;
@property (nonatomic, copy) NSDictionary *seeds;
@property (nonatomic, copy) NSDictionary *overrides;
@property (nonatomic, strong) id pageBackground;
@property (nonatomic, copy) NSDictionary *pagePerPage;
// The out-of-box theme, Chroma's `chroma.black`: a black page with the #2F5BFF accent seed.
+ (instancetype)blackTheme;
- (NSDictionary *)JSONObject;
- (NSData *)JSONData;
+ (instancetype)themeFromJSONData:(NSData *)data error:(NSError **)error;
// The colour this theme gives a page: its per-page override, then its overrides, then its seeds.
- (UIColor *)colorForPage:(NSInteger)page;
@end

// A theme being edited: commit saves it as the chosen theme and into the library.
@interface SGRThemeSession : NSObject
@property (nonatomic, strong) SGRTheme *theme;
+ (instancetype)sessionWithTheme:(SGRTheme *)theme;
+ (SGRTheme *)currentTheme;
- (void)commit;
@end

// A strip of theme previews, one per theme in the library, with the chosen one marked.
@interface SGRThemeStrip : UIView
- (void)build;
- (void)pick:(SGRTheme *)theme;
- (void)makeNew;
- (UIMenu *)menuFor:(SGRTheme *)theme;
- (NSInteger)indexOfChosen;
- (void)libraryChanged:(NSNotification *)note;
@end

// The pages of one theme as a row of swatches, one per page.
@interface SGRThemePageStrip : UIView
- (instancetype)initWithTheme:(SGRTheme *)theme page:(NSInteger)page height:(CGFloat)height;
- (void)changed:(NSNotification *)note;
@end

// A small page drawn in a theme's colours: header, rows and the tab bar, changing page on tap.
// Chroma's builds on SGRSettingsPreview; this build has no such base, so this is a plain UIView.
@interface SGRThemePreviewCardView : UIView
@property (nonatomic, readonly) NSInteger page;
- (instancetype)initWithTheme:(SGRTheme *)theme page:(NSInteger)page;
- (void)draw;
- (void)changed:(NSNotification *)note;
- (void)next;
@end
