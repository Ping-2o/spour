// The cells and small sheets of the local files pages, ported from Chroma's SGRL* family
// (01-core-dylib-members.md). They are the pieces a page of the mod's own draws its list with:
// SGRLSongCell for a song, SGRLNavCell for a folder, an album or an artist, SGRLHeaderCell for a
// section's title, SGRLNoteCell for an empty state, SGRLTitleCell for the page's own title,
// SGRLButtonsCell for play and shuffle, SGRLFieldRow for one tag field of the editor,
// SGRLMoveSheet for moving files between folders, SGRLTagsWatcher for the playing song's tags
// changing under it, SGRLTagsCapsule for the tags button, and SGRLocalInfoSheetRow for the editor's
// entry in a menu.
//
// Every one keeps Chroma's name and its listed properties and methods. They are built on this repo's
// Redesign Kit, not on Chroma's private hero/glass classes, and they subclass the SGRLCell of
// LocalFiles.h.
#import <UIKit/UIKit.h>
#import "LocalFiles.h"
#import "Shared/Player/PlayerState.h"

// Posted when the playing local track's tags were read again (SGRLTagsWatcher).
extern NSNotificationName const SGRLTagsChangedNotification;

#pragma mark - cells

@interface SGRLSongCell : SGRLCell
@property (nonatomic, strong) SGRLImageView *cover;
@property (nonatomic, strong) UILabel *number;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *artist;
@property (nonatomic, strong) UIButton *more;
@property (nonatomic, strong) UIImageView *explicitMark;
@property (nonatomic, copy) void (^moreTapped)(void);
- (void)showSong:(SGLocalSong *)song numbered:(BOOL)numbered;
@end

@interface SGRLNavCell : SGRLCell
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) UIImageView *chevron;
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UILabel *count;
- (void)showTitle:(NSString *)title symbol:(NSString *)symbol count:(NSString *)count;
@end

@interface SGRLHeaderCell : SGRLCell
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UILabel *trailing;
- (void)showTitle:(NSString *)title trailing:(NSString *)trailing;
@end

@interface SGRLNoteCell : SGRLCell
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UIButton *button;
- (void)showText:(NSString *)text button:(NSString *)buttonTitle action:(void (^)(void))action;
@end

@interface SGRLTitleCell : SGRLCell
@property (nonatomic, strong) UILabel *label;
- (void)showTitle:(NSString *)title;
@end

@interface SGRLButtonsCell : SGRLCell
@property (nonatomic, strong) UIButton *play;
@property (nonatomic, strong) UIButton *shuffle;
@property (nonatomic, copy) void (^playTapped)(void);
@property (nonatomic, copy) void (^shuffleTapped)(void);
@end

// One row of the tag editor: a field's name on the left, its value on the right, a checkmark and an
// optional artwork thumbnail on the left edge.
@interface SGRLFieldRow : UIControl
@property (nonatomic) NSUInteger field;
@property (nonatomic) BOOL checked;
@property (nonatomic, strong) UIImageView *check;
@property (nonatomic, strong) UIImageView *thumb;
@property (nonatomic, strong) UILabel *name;
@property (nonatomic, strong) UILabel *value;
@property (nonatomic, strong) UILabel *current;
@property (nonatomic, strong) NSLayoutConstraint *valueTrailing;
@property (nonatomic, strong) NSLayoutConstraint *currentTrailing;
- (instancetype)initWithField:(NSUInteger)field name:(NSString *)name value:(NSString *)value current:(NSString *)current;
- (void)showThumb;
- (void)refreshCheck;
- (void)toggle;
@end

#pragma mark - sheets

// Moves songs into a folder: the folders under the one it starts in, the way back up, and "Move Here".
// `done` is called with the folder's path relative to Documents, nil when cancelled.
@interface SGRLMoveSheet : UITableViewController
@property (nonatomic, copy) NSArray *relatives;
@property (nonatomic, copy) void (^done)(NSString *folder);
- (instancetype)initWithFolder:(NSString *)folder;
- (void)reload;
@end

// A row that opens a menu: a glyph, a word, and the page it presents.
@interface SGRLocalInfoSheetRow : UIControl
@property (nonatomic, strong) UIViewController *menu;
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *heading;
- (instancetype)initWithHeading:(NSString *)heading uri:(NSString *)uri menu:(UIViewController *)menu;
@end

// The tags button of a song row. Chroma gives it no methods of its own; it is kept as the class it is.
@interface SGRLTagsCapsule : UIControl
@end

// Watches the player and, when it moves to or within a local track, reads its tags again and posts
// SGRLTagsChangedNotification, for the pages that show them.
@interface SGRLTagsWatcher : NSObject <SGPlayerStateObserver>
+ (void)start;
@end

#pragma mark - grids and tiles

// Chroma's protocol for a view that can be zoomed as one unit; it carries no methods here.
@protocol SGRZoomUnit <NSObject>
@end

// A tile of an album grid or shelf: the cover, the title and the artist.
@interface SGRLTile : UIControl <SGRZoomUnit>
@property (nonatomic, strong) SGRLImageView *cover;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *artist;
@property (nonatomic) BOOL requested;
- (void)showAlbum:(SGLocalAlbum *)album points:(double)points;
@end

// A grid of album tiles in one table row, `columns` across.
@interface SGRLAlbumsCell : SGRLCell
@property (nonatomic, copy) NSArray<SGLocalAlbum *> *albums;
@property (nonatomic, copy) void (^open)(SGLocalAlbum *album);
@property (nonatomic) NSUInteger columns;
+ (CGFloat)tileWidthForWidth:(CGFloat)width columns:(NSUInteger)columns;
+ (CGFloat)heightForWidth:(CGFloat)width columns:(NSUInteger)columns albums:(NSUInteger)albums;
@end

// A horizontally scrolling shelf of album tiles.
@interface SGRLShelfCell : SGRLCell
@property (nonatomic, copy) NSArray<SGLocalAlbum *> *albums;
@property (nonatomic) BOOL showsYear;
@property (nonatomic, copy) void (^open)(SGLocalAlbum *album);
@end

// A row for an artist: the picture, the name and the count.
@interface SGRLArtistCell : SGRLCell
@property (nonatomic, strong) SGRLImageView *photo;
@property (nonatomic, strong) UILabel *name;
@property (nonatomic, strong) UILabel *count;
@property (nonatomic, strong) UIImageView *chevron;
- (void)showArtist:(SGLocalArtist *)artist;
@end

// A row for a suggested match: the song's cover, the candidate's words and a Review button.
@interface SGRLSuggestCell : SGRLCell
@property (nonatomic, strong) SGRLImageView *cover;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *detail;
@property (nonatomic, strong) UILabel *found;
@property (nonatomic, strong) UIButton *review;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, copy) void (^reviewTapped)(void);
- (void)showMatch:(SGLocalMatch *)match forSong:(SGLocalSong *)song;
@end

// The sheet that walks the suggested matches for one song: the song on top, one candidate at a time,
// and Use, Choose Another and Skip. `done` is called with whether the tags were replaced.
@interface SGRLReview : UIViewController
@property (nonatomic, strong) SGLocalSong *song;
@property (nonatomic, copy) NSArray<SGLocalMatch *> *matches;
@property (nonatomic, copy) void (^done)(BOOL replaced);
- (instancetype)initWithSong:(SGLocalSong *)song matches:(NSArray<SGLocalMatch *> *)matches;
- (SGLocalMatch *)match;
- (NSUInteger)mask;
@end

#pragma mark - liked artist hero

// A weak box around a view, so a hero can point at its page without keeping it alive.
@interface SGRLikedArtistWeakView : NSObject
@property (nonatomic, weak) UIView *view;
@end

// The hero over a liked artist's page: the page itself, and a picture behind it that stretches down
// as the list is pulled and settles as it scrolls. Chroma's is built on SGRHeroPull/SGRHeroBackdrop
// (Redesigned/Kit), which spour does not have, so the pull is read from the enclosing scroll view.
@interface SGRLikedArtistHero : UIView
@property (nonatomic, strong) UIView *backdrop;
@property (nonatomic, strong) UIView *page;
- (void)followPull;
- (void)updateMotion;
- (void)showPicture;
@end
