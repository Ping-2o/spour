// The playlist page's own views and models, beside the hooks in PlaylistHeader.x, PlaylistRows.x,
// PlaylistField.x and PlaylistMenu.x (Playlist.h lists them). Chroma builds these in its Playlist area;
// the shapes and the members here are its, the bodies reconstructed from what each name does.
//
// Threading: main thread only, except where a class says otherwise.
#import <UIKit/UIKit.h>

#pragma mark - placing the header's block

// Where the header's block sits on the page, and how wide each part of it is: the layout's own width,
// the list's, the page's. `layoutViews` and `blockViews` count the views the place has already moved so
// a pass that finds nothing new does nothing, and `hadCover` remembers whether there was a cover to
// measure the block against. `at` is when it was last placed.
@interface SGRPlaylistPlace : NSObject
@property (nonatomic, weak) UIViewController *headerVC;
@property (nonatomic, weak) UIView *block;
@property (nonatomic, weak) UIView *page;
@property (nonatomic) CGSize blockSize;
@property (nonatomic) CGFloat blockX;
@property (nonatomic) CGFloat layoutWidth;
@property (nonatomic) CGFloat listWidth;
@property (nonatomic) CGFloat rootWidth;
@property (nonatomic) NSUInteger layoutViews;
@property (nonatomic) NSUInteger blockViews;
@property (nonatomic) BOOL hadCover;
@property (nonatomic) double at;
@end

// Holds the width it is given onto another view: put it in a page and set `layout` to the view that
// has to be as wide as the page is, and it resizes that view once per width rather than every pass.
@interface SGRPlaylistWidthProbe : UIView
@property (nonatomic, weak) UIView *layout;
@property (nonatomic) CGFloat appliedWidth;
@end

#pragma mark - Liked Songs

// The blue wash behind Liked Songs: a five-stop gradient whose colours come from a small table of
// palettes, one per look and light or dark. `play` is the index of the colour the Play button takes.
// `follow:` takes how far the page has scrolled, 0 at the top, and slides the wash down with it.
typedef struct {
    uint32_t colors[5];   // 0xRRGGBB
    double stops[5];
    NSUInteger count;
    uint32_t play;
} SGRLikedPalette;

@interface SGRLikedBackdrop : UIView
- (instancetype)initWithLook:(NSInteger)look light:(BOOL)light;
- (void)sgr_place;
- (void)follow:(double)progress;
// The colour Play takes for this look, 0xRRGGBB resolved through the same table the wash uses.
- (UIColor *)playColor;
@end

#pragma mark - chapters

// A chapter of a long playlist or episode: its name and the two times it spans.
@interface SGRChapter : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic) double start;
@property (nonatomic) double end;
@end

// The capsule with a chevron that opens a chapter, on the player's chapter bar.
@interface SGRChapterPill : UIControl
@property (nonatomic, readonly) UIImageView *chevron;
- (void)tapped;
@end

#pragma mark - the settings preview

// The small playlist page the settings rows draw themselves on. Chroma's builds on the Kit's
// SGRSettingsPreview; spour's Kit has no such base, so this is a plain UIView with the same job: one
// mock page whose parts are switched on and off, and a ring round the part a row changed.
@interface SGRPlaylistPreviewCard : UIView
- (void)layoutPage:(BOOL)animated;
- (UIView *)partFor:(id)part;
- (void)showPartFor:(id)part;
- (CGRect)ringRectFor:(id)part;
- (void)firstShown;
- (void)takeCover;
@end
