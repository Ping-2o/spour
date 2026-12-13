// The local files pages of the redesign's Library, in the shape Chroma gives them: one page
// (SGRLPage) that lists a folder, an album, an artist or the whole library, a header with the cover
// and the play buttons, and one row model (SGRLRow) driving the cells.
//
// Chroma's classes are in 01-core-dylib-members.md; the UI copy is from 01-core-dylib-strings.md. This
// port keeps their names and their public shape, and builds the screens on the Redesign Kit rather
// than on Chroma's own hero (SGRAppleHero, which spour does not have): SGRLHeroHost hosts the header
// and follows the list's pull.
//
// The engine under it is Shared/LocalFiles (SGLocalLibrary, SGLocalTags, SGRLImporter, ...). Songs
// play through Spotify's own link dispatcher (Shared/Navigation/Links.h), which is how the app opens
// a spotify:local: URI.
//
// Threading: main thread only, except the library reads, which answer on the main queue.
#import <UIKit/UIKit.h>
#import "Settings/SGPage.h"
#import "Shared/LocalFiles/LocalLibrary.h"

typedef NS_ENUM(NSInteger, SGRLMode) {
    SGRLModeLibrary = 0,
    SGRLModeFolder,
    SGRLModeAlbum,
    SGRLModeArtist,
};

typedef NS_ENUM(NSInteger, SGRLRowKind) {
    SGRLRowKindFolder = 0,
    SGRLRowKindSong,
    SGRLRowKindAlbum,
    SGRLRowKindArtist,
    SGRLRowKindAction,
    SGRLRowKindNote,
    SGRLRowKindButtons,
};

#pragma mark - row

// One line of the page: what it draws and what it stands for. `object` is the SGLocalSong, the
// SGLocalAlbum, the SGLocalArtist or the folder path the row opens or plays.
@interface SGRLRow : NSObject
@property (nonatomic) SGRLRowKind kind;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *detail;
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic, strong) id object;
@property (nonatomic, copy) NSArray *items;
@property (nonatomic) NSUInteger index;
@property (nonatomic) BOOL numbered;
@property (nonatomic, copy) void (^action)(void);
@end

#pragma mark - shared pieces

// The base cell: flat on the page, with the one hairline a redesigned list draws from its text's edge.
@interface SGRLCell : UITableViewCell
@property (nonatomic, strong) UIView *line;
- (void)placeLineFrom:(double)x;
// Hides the base cell's own views, for a subclass that draws its own row.
- (void)clearChrome;
// Fills the cell from a row: a cover or a symbol, the title over the detail, a disclosure.
- (void)showRow:(SGRLRow *)row;
@end

// An image view for a song's, album's or artist's artwork, with a placeholder glyph.
@interface SGRLImageView : UIImageView
@property (nonatomic) double placeholderSize;
- (void)clear;
- (void)setGlyph:(NSString *)symbol;
- (void)take:(UIImage *)image token:(NSUInteger)token;
- (void)showSong:(SGLocalSong *)song points:(double)points;
- (void)showAlbum:(SGLocalAlbum *)album points:(double)points;
- (void)showArtist:(SGLocalArtist *)artist points:(double)points;
@end

// The cover of a library card, and the view it drew into.
@interface SGRLibraryCardCover : NSObject
@property (nonatomic, strong) UIView *view;
+ (instancetype)coverOfView:(UIView *)view;
@end

// The filter chips taken off a library header: the views removed, how many cells they were, and the
// last one, so they can be put back.
@interface SGRLibraryClearChips : NSObject
@property (nonatomic, strong) NSHashTable<UIView *> *views;
@property (nonatomic) NSUInteger cells;
@property (nonatomic, strong) UIView *lastCell;
@end

// A small card that previews the library rows, used beside the settings switches.
@interface SGRLibraryPreviewCard : UIView
- (void)addRow:(UIView *)row at:(double)y;
- (void)show:(BOOL)shown;
@end

// A label sized to the library's rows: one line, scaled down rather than clipped.
@interface SGRLibraryRowLabel : UILabel
@end

#pragma mark - header

// The hero under the page's title: the artwork, the title, the creator and the play, shuffle and
// queue buttons.
@interface SGRLHeader : UIView
@property (nonatomic, copy) void (^playTapped)(void);
@property (nonatomic, copy) void (^shuffleTapped)(void);
@property (nonatomic, copy) void (^queueTapped)(void);
@property (nonatomic, copy) void (^creatorTapped)(void);
@property (nonatomic, copy) void (^colorChanged)(void);
@property (nonatomic) BOOL playable;
@property (nonatomic, readonly) BOOL readsCover;
@property (nonatomic, strong) UIColor *pageColor;

- (instancetype)initWithKind:(NSInteger)kind;
- (void)showButtons;
- (void)showTitle:(NSString *)title creator:(NSString *)creator line:(NSString *)line;
- (void)takeColor:(UIColor *)color;
- (void)showCover:(UIImage *)cover;
- (void)showAtHand:(id)hand;
- (void)showPicture:(UIImage *)picture pageColor:(UIColor *)color;
- (void)playMotion:(id)motion;
- (CGFloat)titleTop;
- (CGFloat)heightForWidth:(CGFloat)width;
- (CGFloat)titleBottom;
@end

// Holds the hero and its colour wash, and follows the list as it is pulled down.
@interface SGRLHeroHost : UIView
@property (nonatomic, strong) UIView *hero;
@property (nonatomic, strong) UIView *backdrop;
@property (nonatomic, strong) UIColor *pageColor;
- (void)followPull;
@end

// The page's search field and title, over the list.
@interface SGRLSearchHeader : UIView
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UISearchBar *search;
@end

#pragma mark - page

// The local files page: the library, a folder, an album or an artist, with its search, its sort and
// the import and settings menus.
@interface SGRLPage : SGPage <UISearchBarDelegate>
- (instancetype)initWithMode:(SGRLMode)mode object:(id)object;
@property (nonatomic, readonly) NSString *pageTitle;
@property (nonatomic, readonly) BOOL hasHero;
@end

// The tag editor for one song, opened by URI: title, artist, album and the rest, and the cover.
@interface SGRLocalInfoEditor : UITableViewController
- (instancetype)initWithURI:(NSString *)URI title:(NSString *)title;
@end

// The page for the library, pushed from the library header's menu.
UIViewController *SGRLLocalFilesPage(void);
// The switches (Shared/LocalFiles/LocalFiles.h), on a page of their own.
UIViewController *SGRLLocalFilesSettingsPage(void);
// The Files picker, into `destination` (a folder relative to Documents; nil is the root).
void SGRLLocalFilesImport(UIViewController *host, NSString *destination);
