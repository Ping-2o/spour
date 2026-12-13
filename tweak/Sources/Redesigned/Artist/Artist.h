// The artist redesign: Spotify's artist page kept, with its list and its controls, decluttered and given the
// header the playlist and album pages have, so the three read as one app.
//
// The page is TemplateKit's TemplateView, id=creator-page (trees/clean/artist/01.txt:26, recorded
// 2026-09-16), not the album's CreativeWorkTemplateView: its header is an ImageHeaderView, the photo, the
// name, the listeners and a row of explore, follow, more, shuffle and play, which Spotify shrinks to a 100pt
// bar pinned at the top as the page scrolls; under it a strip of Music / Video / Merch tabs, each a list.
//
//     ArtistField.x     the photo's field behind the whole page, the page kept clear on it, the tab strip
//                       gone (the Music list is the page), the flags the screen forces
//     ArtistHeader.x    the header: the photo full bleed dissolving into the field, and the Kit's
//                       SGRHeaderInfo over it -- the name, the listeners, shuffle, a Play and Follow
//     ArtistSections.x  the sections the Music list carries that are not the artist's music: its videos,
//                       the pick, the countdown, About
//     ArtistFollow.x    whether the artist is followed, from Spotify's collection, for Follow's glyph;
//                       and the artist's Spotify side, its URI and name
//     ArtistLiked.x     the liked songs row's chip: covers, heart, count, chevron
//     ArtistAbout.x     the About button on the biography card and the About sheet
//     ArtistPreview.m   the small artist page at the top of the Artists page
//     ArtistSettings.m  the Artists page itself
//
// Every hook installs only while Redesigned UI is on (SGRedesignedUI); the native look's do not then.
// Threading: main thread only.
#import <UIKit/UIKit.h>

// The redesign's own switches, Mod Settings > Artists, read once at launch like every other. The
// names are Chroma's, so a setting someone made in either build is the one this one reads.
#define SGRKeyArtistHideTabs @"spotifyglass.redesign.artist.hideTabs"          // on: the Music list is the page
#define SGRKeyArtistHideVideos @"spotifyglass.redesign.artist.hideVideos"      // on: the videos leave the list
#define SGRKeyArtistHideAbout @"spotifyglass.redesign.artist.hideAbout"        // off: About stays
#define SGRKeyArtistHidePick @"spotifyglass.redesign.artist.hidePick"          // off: the pick stays
#define SGRKeyArtistHideCountdown @"spotifyglass.redesign.artist.hideCountdown" // off: the countdown stays
#define SGRKeyArtistLikedStyle @"spotifyglass.redesign.artist.likedStyle"      // 0 heart, 1 covers, 2 covers and chevron
#define SGRKeyArtistListenersInAbout @"spotifyglass.redesign.artist.listenersInAbout" // off: under the name
#define SGRKeyArtistAccentPlay @"spotifyglass.redesign.artist.accentPlay"      // off: the Play is white on the field
#define SGRKeyArtistMotion @"spotifyglass.redesign.artist.motion"              // on: the artist photo drifts
#define SGRKeyArtistMusicLayout @"spotifyglass.redesign.artist.musicLayout"    // 0 the pick on a card, 1 Spotify's
#define SGRKeyArtistReleaseShelves @"spotifyglass.redesign.artist.releaseShelves" // on: releases in rows

// Mod Settings > Artists (ArtistSettings.m).
UIViewController *SGRArtistSettingsPage(void);

// ArtistLiked.x. The chip's look: the covers Spotify's liked row shows, the heart and the count, and the
// chevron when the style asks for it. Shared with the Artists page preview (ArtistPreview.m).
@interface SGRArtistLikedDecor : UIView
@property (nonatomic) BOOL showsCovers;
@property (nonatomic) BOOL showsChevron;
- (void)showCount:(NSInteger)count covers:(NSArray<UIImage *> *)covers;
- (CGFloat)wantedWidth;
@end

// ArtistPreview.m. The small artist page at the top of the Artists page, drawn from the switches on it.
@interface SGRArtistPreviewCard : UIView
- (void)conditionsChanged;
+ (CGFloat)wantedHeight;
@end

// ArtistAbout.x. The About sheet for the page `view` is on, with the biography of its card when the
// card is there: from the card's ⓘ, and from a tap on the artist's photo (ArtistHeader.x).
void SGRArtistShowAbout(UIView *view);

// The artist page `view` is on, or nil: the TemplateView with the identifier creator-page.
UIView *SGRArtistPageOf(UIView *view);

// ArtistField.x. The field belongs to the page `view` is on.
//
// The colour the page's field is showing, SGRNeutralField() before one has been read.
UIColor *SGRArtistFieldColor(UIView *view);
// The artist's photo, for the page's field to take its colour from. The same image again is a no-op.
void SGRArtistSetArtwork(UIView *view, UIImage *image);

// ArtistFollow.x. YES once Spotify's collection has said whether the user follows the page's artist, with
// the answer; NO until then. The first call subscribes for the page's lifetime, and `changed` runs on the
// main thread whenever the answer changes.
BOOL SGRArtistFollowing(UIView *page, NSString *moreIdentifier, BOOL *following, void (^changed)(void));
