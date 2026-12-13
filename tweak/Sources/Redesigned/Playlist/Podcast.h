// The podcast redesign: Spotify's show and episode pages kept, with their header, their tabs and their
// episode rows, and the episode player's chapters and transcript, in the same Liquid Glass look as the
// playlist, album and artist pages.
//
//     PodcastParts.h/.m  the small pieces the pages are put together from: a keeper, a pill, a row model
//                        and overlay, a date line, a settings preview, the sort anchor/ask, the speed
//                        watcher, the tab watch, the stage content and a transcript line
//     PodcastPage.m      what a podcast page does with its keys: the parts it hides, the tabs it keeps,
//                        the header's controls, and the episode rows
//     PodcastPages.x     the hooks: SPTHubViewController, SPTEntityHeaderViewController,
//                        Element_List CollectionViewCell and the tabs' TabButton
//     PodcastSettings.m  the Podcasts page of Mod Settings
//
// Every hook installs only while Redesigned UI is on (SGRedesignedUI); the native look's do not then.
// The podcast pages are Spotify's own hub pages (SPTHubViewController), so each hook first checks that
// the page it is on is a show or an episode (SGRPodcastPageKind) before it touches anything.
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Shared/Podcast/SGPodcastTranscript.h"

// The pages.
#define SGRKeyPodcastPages            @"spotifyglass.redesign.podcast.pages"
#define SGRKeyPodcastFullCover        @"spotifyglass.redesign.podcast.fullCover"
#define SGRKeyPodcastGlassControls    @"spotifyglass.redesign.podcast.glassControls"
#define SGRKeyPodcastTabs             @"spotifyglass.redesign.podcast.tabs"

// The episode rows.
#define SGRKeyPodcastEpisodePictures  @"spotifyglass.redesign.podcast.episodePictures"
#define SGRKeyPodcastDescriptionLines @"spotifyglass.redesign.podcast.descriptionLines"
#define SGRKeyPodcastPlayed           @"spotifyglass.redesign.podcast.played"

// What a show or episode page drops.
#define SGRKeyPodcastHideBestPlace    @"spotifyglass.redesign.podcast.hideBestPlace"
#define SGRKeyPodcastHideRatings      @"spotifyglass.redesign.podcast.hideRatings"
#define SGRKeyPodcastHideHostPicks    @"spotifyglass.redesign.podcast.hideHostPicks"
#define SGRKeyPodcastHideMoreLike     @"spotifyglass.redesign.podcast.hideMoreLike"
#define SGRKeyPodcastHideComments     @"spotifyglass.redesign.podcast.hideComments"

// The episode player.
#define SGRKeyPodcastPlayerToolsBeside @"spotifyglass.redesign.podcast.player.toolsBeside"
#define SGRKeyPodcastPlayerChapterBar  @"spotifyglass.redesign.podcast.player.chapterBar"
#define SGRKeyPodcastPlayerTranscript  @"spotifyglass.redesign.podcast.player.transcript"

// PodcastSettings.m: the podcast switches, opened from Mod Settings while the redesign is on.
UIViewController *SGRPodcastSettingsPage(void);

// What kind of podcast page `page` is, read off the URI Spotify's hub page carries: 0 is not one, 1 a
// show, 2 an episode. The URIs are SPTHubViewController's own spt_pageURI/viewURI (classes928.json).
typedef NS_ENUM(NSInteger, SGRPodcastPageKind) {
    SGRPodcastPageNone = 0,
    SGRPodcastPageShow,
    SGRPodcastPageEpisode,
};
SGRPodcastPageKind SGRPodcastPageKindOf(UIViewController *page);

// Pages: YES while the podcast pages are redesigned (SGRKeyPodcastPages, on unless switched off).
BOOL SGRPodcastPagesOn(void);

// The episode player's switches, for Redesigned/Player to read without knowing the keys: tools beside
// the controls (off unless asked), chapters on the progress bar and the transcript button (on).
BOOL SGRPodcastPlayerToolsBeside(void);
BOOL SGRPodcastPlayerChapterBar(void);
BOOL SGRPodcastPlayerTranscript(void);

// The transcript and chapter stage contents, made once and fed by SGPodcastTranscriptDidChangeNotification
// (the speed watcher posts it with the episode's speed, position and length). The Player installs
// -[SGRPodcastStageContent view] as a stage content and calls setBand:duration: on layout, opened when
// the stage opens, stageWillClose when it closes and follow:animated: from the player's position.
// 36-podcast-port.md names the exact call sites in Redesigned/Player.
@class SGRPodcastStageContent;
SGRPodcastStageContent *SGRPodcastTranscriptContent(void);
SGRPodcastStageContent *SGRPodcastChapterContent(void);
// The transcript content's view, for a player that only wants to put it on screen.
UIView *SGRPodcastTranscriptStageView(void);

// The last sort a podcast page's Sort control asked for, or nil. The anchor and the ask are kept on the
// page; a list can read this to know what was picked without hooking the control again.
@class SGRPodcastSortAsk;
SGRPodcastSortAsk *SGRPodcastLastSortAsk(UIViewController *page);

// PodcastPages.x. Each does nothing when the page is not a podcast page or the pages are off.
void SGRPodcastPageDidLoad(UIViewController *page);
void SGRPodcastPageAppeared(UIViewController *page);
void SGRPodcastHeaderLaidOut(UIViewController *header);
void SGRPodcastCellLaidOut(UICollectionViewCell *cell);
void SGRPodcastTabPressed(UIView *button);
