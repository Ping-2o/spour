// Podcast redesign: the hooks on Spotify's show and episode pages (Podcast.h, PodcastPage.m).
//
// Every class and selector here is in the 9.2.8 dump (classes928.json): SPTHubViewController's
// viewDidLoad and viewDidAppear:, SPTEntityHeaderViewController's viewDidLayoutSubviews,
// Element_List CollectionViewCell's layoutSubviews (inherited; the same hook AlbumField.x and
// LibraryRows.x use) and the tabs' TabButton performAction.
//
// The podcast pages are Spotify's own hub pages, the same SPTHubViewController the artist page uses,
// so PodcastPage.m gates everything on the page's URI being a show or an episode before it touches a
// view. Every hook installs only while Redesigned UI is on.
#import "Core/SGCore.h"
#import "Podcast.h"

%hook SPTHubViewController

- (void)viewDidLoad {
    %orig;
    SGRPodcastPageDidLoad((UIViewController *)self);
}

- (void)viewDidAppear:(BOOL)animated {
    %orig;
    SGRPodcastPageAppeared((UIViewController *)self);
}

%end

%hook SPTEntityHeaderViewController

- (void)viewDidLayoutSubviews {
    %orig;
    SGRPodcastHeaderLaidOut((UIViewController *)self);
}

%end

%hook _TtC12Element_List18CollectionViewCell

- (void)layoutSubviews {
    %orig;
    SGRPodcastCellLaidOut((UICollectionViewCell *)self);
}

%end

%hook _TtCOOOE16PodcastUI_ECMKitO19LegacyUI_ECMCoreKit10Components18TabsSectionHeading2UI7Private9TabButton

- (void)performAction {
    %orig;
    SGRPodcastTabPressed((UIView *)self);
}

%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[
        @"SPTHubViewController",
        @"SPTEntityHeaderViewController",
        @"_TtC12Element_List18CollectionViewCell",
    ]);
}
