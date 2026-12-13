// The tab editor: one tab of the bar edited on its own page - its name, its icon from Spotify's
// Encore catalog or the SF Symbols one, its action (a page of its own, or a link) and whether it
// stays on the bar. Ported from Chroma's SGRTabEditor, SGRTabCell, SGRTabPreviewCell,
// SGRNameCell, SGRIconCell, SGRControlsBandCell, SGRIconControls and SGRTabLinkPickerPage
// (01-core-dylib-members.md). The editor writes into a draft dictionary and reports it back
// through `changed`, the same entry shape the Navbar page stores (Navbar.h).
#import <UIKit/UIKit.h>
#import "Settings/SGPage.h"

@interface SGRTabEditor : UIViewController
// The edited entry, once Done; the page is expected to save it.
@property (nonatomic, copy) void (^changed)(NSDictionary *entry);
// Called when the page goes away, however it did.
@property (nonatomic, copy) void (^dismissed)(void);
- (instancetype)initWithEntry:(NSDictionary *)entry;
// Whether the tab is one of Spotify's (no URI of its own), which can be hidden but not removed.
- (BOOL)isStock;
@end

// The icon search's two catalogs.
typedef NS_ENUM(NSInteger, SGRIconCatalog) {
    SGRIconCatalogEncore,
    SGRIconCatalogSymbols,
};

// The catalog switch and the icon search field, in one band over the icon grid.
@interface SGRIconControls : UIView
@property (nonatomic, readonly) UISegmentedControl *catalog;
@property (nonatomic, readonly) UISearchTextField *search;
@end

// The band that holds SGRIconControls: it tells the page where it went on every layout pass, so
// the controls can stick to the top while the icons scroll under them.
@interface SGRControlsBandCell : UICollectionViewCell
@property (nonatomic, copy) void (^moved)(UICollectionViewLayoutAttributes *attributes);
@end

// One icon in the grid, with a ring when it is the tab's.
@interface SGRIconCell : UICollectionViewCell
- (void)showGlyph:(UIImage *)glyph chosen:(BOOL)chosen;
@end

// The name row: a text field in a list cell, owned by the editor.
@interface SGRNameCell : UICollectionViewListCell
@property (nonatomic, readonly) UITextField *field;
@property (nonatomic, weak) id owner;
@end

// A tab in the Navbar page's list: a check, its glyph and its name.
@interface SGRTabCell : UITableViewCell
@property (nonatomic, copy) void (^toggled)(void);
- (void)showEntry:(NSDictionary *)entry;
@end

// A tab as it looks in the bar preview: a lozenge with its glyph and name.
@interface SGRTabPreviewCell : UICollectionViewCell
- (void)showGlyph:(UIImage *)glyph title:(NSString *)title;
@end

// "Add a tab": Spotify's pages, or any link, then back to the editor.
@interface SGRTabLinkPickerPage : SGPage
- (instancetype)initWithDraft:(NSMutableDictionary *)draft;
@end
