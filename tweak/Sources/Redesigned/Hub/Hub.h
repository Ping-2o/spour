// The Hub, ported from Chroma: the community page the mod adds, with the store's shelves, the
// trending and rising rows, the people who make things, the news, the latest release, the setup grid
// and the pages behind a shared item (its detail, a maker's page, a look's page, the look browser,
// search and the release notes).
//
// Everything is drawn from bundled content (Shared/Hub/Hub.h) because spour has no backend: the
// service seam is SGHubServiceHandlerHook, and no view here opens a socket or loads a remote image.
// The Hub is the redesign's page, so every hook file that ever opens it is gated on SGRedesignedUI.
//
//     HubViews.m    the small pieces: a press, the Discord row, the phone screen, the bars and curve,
//                   the release card, the news carousel, a trend row, a pair cell, a person card
//     HubShelves.m  the horizontal shelves and hero: items, rising, people, looks, the setup grid
//     HubPages.m    SGHubPageController and the pages it opens: detail, maker, search, looks browse,
//                   a look, the releases
//
// Threading: main thread only, as everything UIKit here is.
#import <UIKit/UIKit.h>
#import "Shared/Hub/Hub.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGPage.h"

@class SGHubItem, SGHubPerson, SGHubShelf, SGHubSetupTile;

#pragma mark - small pieces

// A control that dips under a finger, the base of the Hub's buttons.
@interface SGHubPress : UIControl
@end

// The "make one" tile: a dashed border and a glyph.
@interface SGHubMake : SGHubPress
+ (NSString *)words;
@end

// A news notice: its message and when it happened.
@interface SGHubNotice : SGHubPress
- (instancetype)initWithItem:(SGNewsItem *)item;
@property (nonatomic, strong) SGNewsItem *item;
- (CGFloat)heightForWidth:(CGFloat)width;
@end

// The Discord row: its glyph and its word.
@interface SGHubDiscord : UIView
@end

typedef NS_ENUM(NSInteger, SGHubChrome) {
    SGHubChromePlayer = 0,
    SGHubChromeLyrics,
    SGHubChromeTabBar,
};
// A drawn iPhone chrome, for a preview that has no live view to put in it.
@interface SGHubChromeView : UIView
- (instancetype)initWithChrome:(SGHubChrome)chrome;
@property (nonatomic) SGHubChrome chrome;
- (void)drawPlayer:(double)progress;
- (void)drawLyrics:(double)progress;
@end

// A smooth curve through the numbers, filled under.
@interface SGHubCurveView : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *curve;
@property (nonatomic, strong) UIColor *ink;
@end

// The bars of a week, one per day.
@interface SGHubDayBars : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *days;
@property (nonatomic, strong) UIColor *ink;
@end

// Thirty days of bars with their dates.
@interface SGHubBars : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *days;
@end

// A phone with the item's screen on it: a still while nothing is live, the live view when one is.
@interface SGHubLiveScreen : UIView
- (instancetype)initWithItem:(SGHubItem *)item size:(CGSize)size;
@property (nonatomic, readonly) UIView *still;
@property (nonatomic, strong) UIView *live;
@end

// The latest release at the top of the Hub, and the way into the notes.
@interface SGHubReleaseCard : UIView
@property (nonatomic, copy) NSString *newest;
@property (nonatomic, copy) void (^openNotes)(void);
- (NSString *)statusAt:(NSTimeInterval)now;
- (CGFloat)heightForWidth:(CGFloat)width;
@end

// The news carousel: one card per item, paged, its dots under it.
@interface SGHubNewsView : UIView
@property (nonatomic, copy) NSArray<SGNewsItem *> *items;
@property (nonatomic) CGFloat inset;
- (CGFloat)heightForWidth:(CGFloat)width;
- (void)markShown;
@end

// One row of the trending list: rank, name, byline and its bars.
@interface SGHubTrendRow : UIControl
@property (nonatomic, strong) SGHubItem *item;
@property (nonatomic, readonly) UILabel *rank;
@property (nonatomic, readonly) UILabel *name;
@property (nonatomic, readonly) UILabel *byline;
@property (nonatomic, readonly) UIView *trend;
@property (nonatomic, readonly) UIView *bars;
@property (nonatomic, readonly) UIView *thumb;
@property (nonatomic, readonly) UIView *control;
@property (nonatomic, readonly) UIView *rule;
@end

// A label and a value, the detail page's rows.
@interface SGHubPairCell : UITableViewCell
@property (nonatomic, readonly) UILabel *label;
@property (nonatomic, readonly) UILabel *value;
+ (CGFloat)split:(CGFloat)width;
+ (CGFloat)heightFor:(NSString *)value label:(NSString *)label width:(CGFloat)width;
@end

// A table cell that holds a view, sized by it.
@interface SGHubViewCell : UITableViewCell
@property (nonatomic, strong) UIView *held;
@property (nonatomic) BOOL wide;
@end

// A person as a card: their letter, their name, what they have made.
@interface SGHubPersonCard : UIControl
- (instancetype)initWithPerson:(SGHubPerson *)person locked:(BOOL)locked;
@property (nonatomic, strong) SGHubPerson *person;
@end

#pragma mark - shelves

// The trending list, two columns of rows that scroll together.
@interface SGHubTrendingView : UIScrollView
@property (nonatomic) CGFloat inset;
- (void)showItems:(NSArray<SGHubItem *> *)items owner:(UIViewController *)owner locked:(BOOL)locked;
+ (CGFloat)height;
@end

// The rising row: what went up this week against the week before.
@interface SGHubRisingView : UIScrollView
@property (nonatomic) CGFloat inset;
- (void)showItems:(NSArray<SGHubItem *> *)items owner:(UIViewController *)owner locked:(BOOL)locked;
+ (CGFloat)height;
@end

// The people row.
@interface SGHubPeopleView : UIScrollView
@property (nonatomic) CGFloat inset;
- (void)showPeople:(NSArray<SGHubPerson *> *)people owner:(UIViewController *)owner locked:(BOOL)locked;
+ (CGFloat)height;
@end

// A horizontal shelf of items.
@interface SGHubShelfView : UIScrollView
@property (nonatomic) CGFloat inset;
- (void)showItems:(NSArray<SGHubItem *> *)items owner:(UIViewController *)owner locked:(BOOL)locked
          screens:(BOOL)screens ranked:(BOOL)ranked;
+ (CGFloat)heightFor:(NSArray<SGHubItem *> *)items;
@end

// The looks shelf: bigger tiles, each a whole design.
@interface SGHubLooksShelf : UIScrollView
@property (nonatomic) CGFloat inset;
@property (nonatomic, weak) UIViewController *owner;
@property (nonatomic, copy) void (^changed)(void);
@property (nonatomic, copy) NSArray<SGHubItem *> *looks;
- (void)load;
- (void)show:(NSArray<SGHubItem *> *)looks;
+ (CGFloat)height;
@end

// One look's tile.
@interface SGHubLookTile : UIControl
@property (nonatomic, strong) SGHubItem *look;
@property (nonatomic, copy) void (^opened)(SGHubItem *look);
+ (CGFloat)heightForWidth:(CGFloat)width;
@end

// The hero: this week's biggest, a switch between the week and all time, the item's numbers.
@interface SGHubHeroView : UIView
@property (nonatomic, weak) UIViewController *owner;
@property (nonatomic) BOOL locked;
@property (nonatomic, copy) void (^switched)(BOOL allTime);
- (void)showItems:(NSArray<SGHubItem *> *)items days:(NSInteger)days allTime:(BOOL)allTime;
+ (CGFloat)heightForWidth:(CGFloat)width;
@end

// The "your setup" grid of tiles.
@interface SGHubSetupGrid : UIScrollView
@property (nonatomic, copy) NSArray<SGHubSetupTile *> *tiles;
@property (nonatomic) CGFloat inset;
+ (CGFloat)heightFor:(NSUInteger)count;
@end

@interface SGHubSetupButton : SGHubPress
- (instancetype)initWithTile:(SGHubSetupTile *)tile;
@property (nonatomic, strong) SGHubSetupTile *tile;
@end

#pragma mark - pages

// The Hub itself: the hero, trending, shelves by kind, people, news, the release and the setup grid.
@interface SGHubPageController : SGPage
+ (NSString *)title;
@end

// One shared item's page: the phone, its name, maker, hearts and the rows about it.
@interface SGHubDetail : SGPage
- (instancetype)initWithItem:(SGHubItem *)item;
@end

// Everything one maker shared.
@interface SGHubMaker : SGPage
- (instancetype)initWithHandle:(NSString *)handle name:(NSString *)name;
@end

// Search across the bundled items.
@interface SGHubSearch : SGPage
@end

// All the looks, by kind and by order.
@interface SGHubLooksBrowse : SGPage
@end

// One look, big, with Use / Open / Heart.
@interface SGHubLookPageController : SGPage
- (instancetype)initWithLook:(SGHubItem *)look;
@end

// A row of looks in a table.
@interface SGHubLookGridCell : UITableViewCell
@property (nonatomic, copy) void (^opened)(SGHubItem *look);
- (void)showLooks:(NSArray<SGHubItem *> *)looks columns:(NSInteger)columns;
@end

// The release notes of the running version.
@interface SGHubReleasesController : SGPage
- (instancetype)initWithVersion:(NSString *)version;
@end

// Opens the Hub from `source` (a view on the tab bar): pushed if it can go on Spotify's stack.
void SGHubOpen(UIView *source);
