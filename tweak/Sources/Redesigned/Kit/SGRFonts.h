// The redesign's font store: one typeface for the whole app, picked from the fonts iOS ships and
// from files of your own. A font is imported by SGRFontImporter, kept in the app's Documents and
// registered with CoreText, and its identifier is stored under SGRKeyFont; SGRFont (SGRTokens.h)
// asks the store for every font it hands out, so the choice reaches every redesigned screen.
//
// Built-ins are named by family ("builtin:Avenir Next"), imported files by name ("file:MyFont.ttf");
// an unset or unknown choice is Spotify's own font.
#import <UIKit/UIKit.h>
#import "Settings/SGPage.h"

#define SGRKeyFont @"spotifyglass.redesign.font"
// What it was called before it took the redesign prefix; the store moves it over.
#define SGRKeyFontWas @"spotifyglass.font"
// Chroma stores an index into its family list (the dict literal in its dylib is
// {spotifyglass.font: 5}); that list, from its member dump, runs SF Mono, SF Rounded, New York,
// San Francisco, Avenir Next, Helvetica Neue, Futura, ... so 5 is Helvetica Neue, which iOS ships.
// An unset key is that family here; "system" is Spotify's own font.
#define SGRDefaultFontIdentifier @"builtin:Helvetica Neue"

extern NSNotificationName const SGRFontStoreChangedNotification;

typedef NS_ENUM(NSInteger, SGRFontKind) {
    SGRFontKindAll = 0,
    SGRFontKindSans,
    SGRFontKindSerif,
    SGRFontKindMono,
    SGRFontKindDisplay,
    SGRFontKindHandwriting,
};

// One face the store offers: a family iOS ships, or a file of the user's.
@interface SGRFontEntry : NSObject
@property (nonatomic, copy, readonly) NSString *identifier;   // what SGRKeyFont stores
@property (nonatomic, copy, readonly) NSString *name;
@property (nonatomic, copy, readonly) NSString *designer;
@property (nonatomic, copy, readonly) NSString *about;
@property (nonatomic, copy, readonly) NSString *family;
@property (nonatomic, readonly) SGRFontKind kind;
@property (nonatomic, strong, readonly) NSURL *fileURL;         // nil for a built-in
@property (nonatomic, readonly, getter=isBuiltIn) BOOL builtIn;
@property (nonatomic, readonly, getter=isInUse) BOOL inUse;
@property (nonatomic, readonly) BOOL available;
- (UIFont *)fontOfSize:(CGFloat)size weight:(UIFontWeight)weight;
@end

@interface SGRFontStore : NSObject
@property (class, nonatomic, readonly) SGRFontStore *shared;
@property (nonatomic, copy, readonly) NSArray<SGRFontEntry *> *builtIns;
@property (nonatomic, copy, readonly) NSArray<SGRFontEntry *> *yours;
@property (nonatomic, strong, readonly) SGRFontEntry *current;   // nil while Spotify's own font is used
- (NSArray<SGRFontEntry *> *)entriesOfKind:(SGRFontKind)kind;
- (void)useEntry:(SGRFontEntry *)entry;
// Copies each file into the store, registers it and tells the pages. NO with a reason when none of
// the files could be read.
- (BOOL)importURLs:(NSArray<NSURL *> *)urls problem:(NSString **)problem;
- (void)removeEntry:(SGRFontEntry *)entry;
// The chosen face at the size, or nil to keep the system font.
- (UIFont *)fontOfSize:(CGFloat)size weight:(UIFontWeight)weight;
@end

// A rounded plate under a specimen: a soft gradient with a glass pane over it, or a flat fill.
@interface SGRFontPlate : UIView
@property (nonatomic, strong) UIColor *fill;
@property (nonatomic, getter=isFlat) BOOL flat;
- (instancetype)initWithRadius:(CGFloat)radius;
@end

// A font in the store's grid: its plate, a name, a line of meta and the specimen.
@interface SGRFontTile : UIControl
@property (nonatomic, strong) SGRFontEntry *entry;
@property (nonatomic, getter=isDimmed) BOOL dimmed;
- (void)refresh;
+ (CGFloat)plateHeightFor:(CGFloat)width;
+ (CGFloat)heightFor:(CGFloat)width;
@end

// A font's page header: the specimen large, its name, designer and about.
@interface SGRFontHero : UIView
@property (nonatomic, strong) SGRFontEntry *entry;
+ (CGFloat)plateHeightFor:(SGRFontEntry *)entry width:(CGFloat)width;
+ (CGFloat)heightFor:(SGRFontEntry *)entry width:(CGFloat)width;
@end

// The segmented control over the store's grid.
@interface SGRFontStoreHeader : UIView
@property (nonatomic, strong) UISegmentedControl *kinds;
@property (nonatomic, weak) UITableView *table;
@end

// The store: a grid of tiles by kind, the fonts of your own, and a + that imports files.
@interface SGRFontStorePage : SGPage
@end

// One font: the hero and its actions (use, remove).
@interface SGRFontDetailPage : SGPage
- (instancetype)initWithEntry:(SGRFontEntry *)entry;
@end

// The document picker behind the store's +.
@interface SGRFontImporter : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, weak) UIViewController *page;
@end
