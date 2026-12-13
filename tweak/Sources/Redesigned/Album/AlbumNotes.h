// Album redesign: the editors' notes, under Play or under the tracks, the way the Music app sets
// them, and the sheet the whole note opens in.
//
// The notes are Spotify's own text, read off the album page (AlbumHeader.x / AlbumSections.x) -- the
// redesign does not fetch anything. A note longer than the control is cut at the last line that fits
// and the control opens the sheet with all of it; the sheet is a plain scroll of the album, the artist
// and the note on the page's field colour.
//
// Ownership: the page that adds the control keeps it; the sheet is presented and releases itself.
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGRAlbumNotes : UIControl
// `blurb` is the note as the page read it, `full` YES when it is already all of it (the sheet is then
// the same text, still opened, since a label can clip).
- (instancetype)initWithAlbum:(NSString *)album artist:(NSString *)artist blurb:(NSString *)blurb full:(BOOL)full;
// The colour of the text and of the rule over it; SGRSecondary by default.
@property (nonatomic, copy) UIColor *tint;
// The note itself, as the page read it.
@property (nonatomic, copy, readonly) NSString *note;
// The height the control wants at `width`, for a capped preview or the whole note.
- (CGFloat)heightForWidth:(CGFloat)width;
- (void)openNote;
@end

@interface SGRAlbumNotesSheet : UIViewController
- (instancetype)initWithAlbum:(NSString *)album artist:(NSString *)artist note:(NSString *)note field:(UIColor *)field;
@end
