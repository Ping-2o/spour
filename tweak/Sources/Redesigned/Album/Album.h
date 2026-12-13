// The album redesign: Spotify's album page kept, with its header, its track list and its controls, and laid
// out the way the Music app lays an album out -- the same page the playlist redesign gives a playlist, so
// the two read as one app.
//
// The album page is not the playlist's. It is built by the Creative Work Platform out of the element
// framework (trees/clean/album/01.txt: CreativeWorkPlatform.CreativeWorkTemplateView, a header element over
// one list), its header is a column of stack views rather than a plain block, and its play and shuffle
// float over the page instead of scrolling with the header. So none of Redesigned/Playlist/ is shared: only
// the Kit is, which is what keeps the look the same.
//
//     AlbumField.x     the artwork field behind the whole page, the artwork it is read from, the flags the
//                      screen forces
//     AlbumHeader.x    the header: the cover full bleed at the top dissolving into the field, and the Kit's
//                      SGRHeaderInfo over it -- title, artist, kind and date, shuffle, a white Play, add
//     AlbumRows.x      the track rows on the field with no surface of their own and a hairline between them
//     AlbumSections.x  everything under the tracks dropped but what the album itself says
//     AlbumParts.h/.m  the small pieces the page is put together from (place, cover read, width probe,
//                      latest box, line counter, more tint, taken out)
//     AlbumNotes.h/.m  the editors' notes under Play or under the tracks, and their sheet
//     AlbumPreview.h/.m the two previews on the Albums page of Mod Settings
//     CoverParts.h/.m  the cover page's parts, SGRAlbumFootDate to SGRCoverThumbLook
//     AlbumOwnCoverAdd.h/.m  adding your own cover (kept apart: the Kit already has a function of the name)
//     AlbumSettings.m  the Albums page of Mod Settings
//
// Every hook installs only while Redesigned UI is on (SGRedesignedUI); the native look's do not then.
// Threading: main thread only.
#import <UIKit/UIKit.h>

// The header's cover: 0 full screen (the cover across the top of the page), 1 with CD (the disc slides
// out from behind it). SGRKeyAlbumCover is the choice; the rest are what it switches.
#define SGRKeyAlbumCover @"spotifyglass.redesign.album.cover"
#define SGRKeyAlbumFullCover @"spotifyglass.redesign.album.fullCover"
#define SGRKeyAlbumDisc @"spotifyglass.redesign.album.disc"
#define SGRKeyAlbumDiscFallback @"spotifyglass.redesign.album.discFallback"
#define SGRKeyAlbumDiscTilt @"spotifyglass.redesign.album.discTilt"
#define SGRKeyAlbumDiscSlide @"spotifyglass.redesign.album.discSlide"
#define SGRKeyAlbumDiscMotion @"spotifyglass.redesign.album.discMotion"

// The header's own look.
#define SGRKeyAlbumHeaderStyle @"spotifyglass.redesign.album.headerStyle"
#define SGRKeyAlbumGlassControls @"spotifyglass.redesign.album.glassControls"
#define SGRKeyAlbumAccentPlay @"spotifyglass.redesign.album.accentPlay"
#define SGRKeyAlbumArtistPicture @"spotifyglass.redesign.album.artistPicture"
#define SGRKeyAlbumLogos @"spotifyglass.redesign.album.logos"
#define SGRKeyAlbumLogoSources @"spotifyglass.redesign.album.logoSources"
#define SGRKeyAlbumCoverSources @"spotifyglass.redesign.album.coverSources"
#define SGRKeyAlbumLooks @"spotifyglass.redesign.album.looks"

// The track list.
#define SGRKeyAlbumTrackNumbers @"spotifyglass.redesign.album.trackNumbers"
#define SGRKeyAlbumPlayCounts @"spotifyglass.redesign.album.playCounts"

// The editors' notes: 0 under Play, 1 under the tracks.
#define SGRKeyAlbumNotesPlace @"spotifyglass.redesign.album.notesPlace"
#define SGRKeyAlbumHideNotes @"spotifyglass.redesign.album.hideNotes"

// What the page drops under the tracks.
#define SGRKeyAlbumHideMoreBy @"spotifyglass.redesign.album.hideMoreBy"
#define SGRKeyAlbumHideVideos @"spotifyglass.redesign.album.hideVideos"
#define SGRKeyAlbumHideConcerts @"spotifyglass.redesign.album.hideConcerts"
#define SGRKeyAlbumHideMerch @"spotifyglass.redesign.album.hideMerch"
#define SGRKeyAlbumHideYouMightLike @"spotifyglass.redesign.album.hideYouMightLike"

// The ones spour had before the port, kept as they were: the cover's Apple Music motion, the two artist
// filters and the explicit tags. SGRKeyHideAlbumArtists is the "Album artist on every track" switch the
// album page has always had (Chroma's hideTrackArtists); the other two are spour's own.
#define SGRKeyAnimatedCovers @"spotifyglass.redesign.animatedcovers"
#define SGRKeyHideAlbumArtists @"spotifyglass.redesign.hideAlbumArtists"
#define SGRKeyHideAllAlbumArtists @"spotifyglass.redesign.hideAllAlbumArtists"
#define SGRKeyHideExplicitAlbumTags @"spotifyglass.redesign.hideExplicitAlbumTags"

UIViewController *SGRAlbumSettingsPage(void);

// The album page `view` is on, or nil: the CreativeWorkTemplateView that carries the header, the list and
// the two floating controls (trees/clean/album/01.txt:22).
UIView *SGRAlbumPageOf(UIView *view);

// AlbumField.x. The field belongs to the page `view` is on, found by walking up from it, so two album pages
// on the navigation stack keep a field each.
//
// The colour the page's field is showing, SGRNeutralField() before one has been read: what the header's
// cover has to dissolve into for there to be no seam.
UIColor *SGRAlbumFieldColor(UIView *view);
// The cover of the page `view` is on, for its field to take its colour from. The same image again is a no-op.
void SGRAlbumSetArtwork(UIView *view, UIImage *image);
