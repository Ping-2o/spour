// Album redesign: the small parts the album page is put together from, each one the member dump of
// Chroma's class of the same name (01-core-dylib-members.md). They are kept apart from the page's hooks
// so the header, the rows and the sections can share them without importing each other.
//
//     SGRAlbumPlace       what the header has to place: its title, its cover, the block they sit in,
//                         the height it measured, and how many views are header's and page's
//     SGRAlbumCoverRead   one reading of the cover: where it came from, the colour taken off it, how
//                         long the read took, and the look it settled on
//     SGRAlbumWidthProbe  a view that records the width its parent gives it, so a page lays out once
//                         per width rather than once per pass
//     SGRLatestBox        a box that keeps the latest of something -- the pinned ⋯ of a page -- so a
//                         pass that finds a newer one replaces the old without a second reference
//     SGRLineCounter      how many lines a text takes at a width, by the same layout the label uses
//     SGRMoreTint         the tint over a ⋯ glyph, and the view that hides it while it is off
//     SGRAlbumTakenOut    the views a page concealed, so another album page does not conceal them twice
//
// Threading: main thread only (the probe, the counter and the tint are UIKit / Core Animation objects).
#import <UIKit/UIKit.h>

#pragma mark - SGRAlbumPlace

// Where the header's pieces are, read off Spotify's own header on every pass. Weak references: the
// place describes views the header owns, it does not keep them alive.
@interface SGRAlbumPlace : NSObject
@property (nonatomic, weak) UIView *titleRow;
@property (nonatomic, weak) UIView *cover;
// The block the title and the cover sit in (the header's top group), and the one that spaces it.
@property (nonatomic, weak) UIView *spacerParent;
// The header's own size, and what it takes below the cover: its text's content height and the gap
// between the cover and the title.
@property (nonatomic) CGSize headerSize;
@property (nonatomic) CGFloat content;
@property (nonatomic) CGFloat spacer;
// How many views the header has and how many the page: the header's count is the one that grows as
// its buttons arrive, and the page's tells a fresh page from one reused with an old header.
@property (nonatomic) NSUInteger headerViews;
@property (nonatomic) NSUInteger pageViews;
// YES when the title is laid beside the cover rather than under it.
@property (nonatomic) BOOL beside;
@end

#pragma mark - SGRAlbumCoverRead

// One read of an album's cover, the numbers the hero keeps to know whether it must read again. `look`
// is whatever a page's palette hands back (SGRPalette), kept untyped because the album only passes it
// along.
@interface SGRAlbumCoverRead : NSObject
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *source;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic) double start;
@property (nonatomic) double blur;
@property (nonatomic) double mixLength;
@property (nonatomic) BOOL vision;
@property (nonatomic) BOOL final;
@property (nonatomic, copy) NSString *visionKept;
@property (nonatomic) double ms;
@property (nonatomic, strong) id look;
@end

#pragma mark - SGRAlbumWidthProbe

// A view with no drawing of its own, put in a page to be told the width the page gives it. Its
// -layoutSubviews runs before its children's, so reading appliedWidth from a sibling's pass is the
// current width, not the last one.
@interface SGRAlbumWidthProbe : UIView
@property (nonatomic) CGFloat appliedWidth;
@end

#pragma mark - SGRLatestBox

// One slot for the latest of a thing, so a page that finds a new pinned ⋯ on every pass keeps one.
@interface SGRLatestBox : NSObject
@property (nonatomic, strong) id button;
@end

#pragma mark - SGRLineCounter

// Counts the lines a text takes in a box of one width, with the text kit a label lays out with, so a
// capped preview and its "more" mark agree with what the label actually draws.
@interface SGRLineCounter : NSObject
- (instancetype)initWithWidth:(CGFloat)width;
// The lines `text` (an NSString or an NSAttributedString) takes, at most `limit`; `end` is set to the
// character index the last counted line ends at, ready to cut a preview there.
- (NSUInteger)linesOf:(id)text limit:(NSUInteger)limit end:(NSUInteger *)end;
@end

#pragma mark - SGRMoreTint

// The tint on a ⋯ glyph: `source` is the colour it takes, `hider` the view that goes while the glyph
// is off. A layer, so it costs nothing per frame over a scrolling page.
@interface SGRMoreTint : CALayer
@property (nonatomic, copy) NSString *glyph;
@property (nonatomic, strong) UIColor *source;
@property (nonatomic, weak) UIView *hider;
@end

#pragma mark - SGRAlbumTakenOut

// What one album page concealed, kept on that page: Spotify's header column, the floating Play and
// shuffle, and the cover square. A page that comes back finds them still concealed; another page
// opening over it takes its own, and the two never write to the same view.
@interface SGRAlbumTakenOut : NSObject
@property (nonatomic, strong) NSArray<UIView *> *views;
// Which views are in `views`, by pointer as a string, so a second pass of the same page does not add
// one again.
@property (nonatomic, strong) NSDictionary<NSString *, NSNumber *> *ties;
@end
