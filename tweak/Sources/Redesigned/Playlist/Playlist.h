// The playlist redesign: Spotify's playlist page kept, with its controllers, its header and its list, and
// laid out the way the Music app lays a playlist out. Liked Songs and a playlist of the user's own are the
// same page (trees/clean/liked-songs/01.txt, own-playlist/01.txt: one FTPViewController, one
// SPTFreeTierPlaylistEncoreHeaderViewController), so one redesign covers all three. Album and artist pages
// are built by another framework and are left alone.
//
//     PlaylistField.x   the artwork field behind the whole page, the artwork it is read from, the flags
//                       the screen forces
//     PlaylistHeader.x  the header: the cover full bleed at the top dissolving into the field, the title,
//                       the creator and the length centred under it, and one row of glass controls --
//                       shuffle, a prominent Play capsule, add, and more where Spotify still has it
//     PlaylistRows.x    the track rows on the field with no surface of their own, rounded artwork, a
//                       hairline between them, and the curation pills collapsed
//     PlaylistMenu.x    Sort and Mix, the two of the curation pills the ⋯ menu does not already offer,
//                       put on that menu's own sheet
//
// Every hook installs only while Redesigned UI is on (SGRedesignedUI); the native look's do not then.
// Threading: main thread only.
//
// The playlist page's own switches, all read at launch except headerStyle, hideLine, hideDescription,
// hideCreatorPicture and curationPills, which the header and the list rows read on every pass (a
// restart still makes each one certain):
//
//     fullCover          the cover runs full bleed across the top (off keeps Spotify's artwork square)
//     headerStyle        which header the page shows: the Music app's (0) or Spotify's own block (1)
//     glassControls      the find bar's field and button in glass
//     accentPlay         Play's glyph and word in the accent colour rather than the field's
//     hideLine           the creator-and-length line
//     hideCreatorPicture the picture in the creator line (nothing draws one yet: see PlaylistHeader.x)
//     hideDescription    the description under the controls
//     curationPills      Add, Edit, Sort and Mix left over the tracks instead of on the ⋯ sheet
//     hideRecommended    Recommended songs under the tracks
//     pullToFind         pulling the page down opens its search field
#import <UIKit/UIKit.h>

#define SGRKeyPlaylistFullCover          @"spotifyglass.redesign.playlist.fullCover"
#define SGRKeyPlaylistHeaderStyle        @"spotifyglass.redesign.playlist.headerStyle"
#define SGRKeyPlaylistGlassControls      @"spotifyglass.redesign.playlist.glassControls"
#define SGRKeyPlaylistAccentPlay         @"spotifyglass.redesign.playlist.accentPlay"
#define SGRKeyPlaylistHideLine           @"spotifyglass.redesign.playlist.hideLine"
#define SGRKeyPlaylistHideCreatorPicture @"spotifyglass.redesign.playlist.hideCreatorPicture"
#define SGRKeyPlaylistHideDescription    @"spotifyglass.redesign.playlist.hideDescription"
#define SGRKeyPlaylistCurationPills      @"spotifyglass.redesign.playlist.curationPills"
#define SGRKeyPlaylistHideRecommended    @"spotifyglass.redesign.playlist.hideRecommended"
#define SGRKeyPlaylistPullToFind         @"spotifyglass.redesign.playlist.pullToFind"

// PlaylistSettings.m: the page's switches, opened from Mod Settings while the redesign is on.
UIViewController *SGRPlaylistSettingsPage(void);

// The page's list (trees/clean/playlist/02.txt:23).
extern NSString *const SGRPlaylistListIdentifier;
// PlaylistMenu.x. The row of curation pills over the first track (own-playlist/01.txt:33).
extern NSString *const SGRPlaylistCurationIdentifier;
// The page keeps the curation row the cell `cell` is laying out, so the ⋯ sheet has Spotify's own Sort and
// Mix buttons to fire once the list has scrolled past them. Does nothing for any other cell.
void SGRPlaylistTakeCuration(UIView *cell);
// And keeps Spotify's own Sort button from the header's find-on-page toolbar, which sorts the same list
// and, unlike the pill, is in the header rather than in a cell the list reuses.
void SGRPlaylistTakeSort(UIView *page, UIView *button);

// The playlist page `view` is on, or nil: SPTFreeTierPlaylistEncoreHeaderViewController's own view, the one
// the tree names PL.Header, for anything under the header, and FTPViewController's view for the list.
UIViewController *SGRPlaylistHeaderOf(UIView *view);
// The page `view` is on -- FTPViewController's own view, the one the field and the pinned ⋯ belong to --
// or nil when it is on no playlist page.
UIView *SGRPlaylistPageOf(UIView *view);

// PlaylistField.x. The field belongs to the page `view` is on, found by walking up from it, so two playlist
// pages on the navigation stack keep a field each.
//
// The colour the page's field is showing, SGRNeutralField() before one has been read: what the header's
// cover has to dissolve into for there to be no seam.
UIColor *SGRPlaylistFieldColor(UIView *view);
// The cover of the page `view` is on, for its field to take its colour from. The same image again is a no-op.
void SGRPlaylistSetArtwork(UIView *view, UIImage *image);
