// The redesign's Home keys, in one place: HomeSections.x, HomeTiles.m and HomeSettings.m all read
// them, and a key is spelled once. Every one starts with "spotifyglass.redesign.home.".
//
// Chroma's Home also has keys for the colour behind Top picks (songColor, songColorLibrary,
// songColorSpeed, songColorPulse). The hero reads songColor, its speed and its pulse; songColorLibrary
// is the Library's key and is read there, not here.
#import <Foundation/Foundation.h>

// Podcasts, episodes and audiobooks out of Home (HomeSections.x).
#define SGRHomeHidePodcasts @"spotifyglass.redesign.home.hidePodcasts"
// Show names taken out as well, comma separated (HomeSections.x).
#define SGRHomePodcastNames @"spotifyglass.redesign.home.podcastNames"

// Video and playlist previews kept rather than dropped (HomeSections.x): off by default.
#define SGRHomeShowPreviews @"spotifyglass.redesign.home.showPreviews"
// Song suggestions kept rather than dropped (HomeSections.x): off by default, as Chroma has it.
#define SGRHomeShowSuggestions @"spotifyglass.redesign.home.showSuggestions"

// The shortcuts grid, the DJ and the Friday shelves (HomeSections.x, HomeFriday.m).
#define SGRHomeHideShortcuts @"spotifyglass.redesign.home.hideShortcuts"
#define SGRHomeHideDJ @"spotifyglass.redesign.home.hideDJ"
#define SGRHomeHideFriday @"spotifyglass.redesign.home.hideFriday"

// Shortcut tiles on glass, tinted by their cover (HomeTiles.m).
#define SGRHomeGlassShortcuts @"spotifyglass.redesign.home.glassShortcuts"

// The Top picks hero (HomeHero.m): on, the colour behind it from the centred cover, the cover mirrored,
// and the last shelf kept while the next loads. topPicksSection is one shelf key; topPicksSections a
// comma-separated list whose first name wins (HomeHero +shelfKey).
#define SGRHomeTopPicks @"spotifyglass.redesign.home.topPicks"
#define SGRHomeTopPicksColor @"spotifyglass.redesign.home.topPicksColor"
#define SGRHomeTopPicksSection @"spotifyglass.redesign.home.topPicksSection"
#define SGRHomeTopPicksSections @"spotifyglass.redesign.home.topPicksSections"
#define SGRHomeMirror @"spotifyglass.redesign.home.mirror"
#define SGRHomeSnapshot @"spotifyglass.redesign.home.snapshot"

// Song colours (HomeHero.m): the cover's colour behind the hero, the pace it changes at (0 Slow,
// 1 Normal, 2 Fast) and whether it breathes. songColor takes the place of topPicksColor, as in
// Chroma; the Library's key is the Library's, not Home's.
#define SGRHomeSongColor @"spotifyglass.redesign.home.songColor"
#define SGRHomeSongColorSpeed @"spotifyglass.redesign.home.songColorSpeed"
#define SGRHomeSongColorPulse @"spotifyglass.redesign.home.songColorPulse"
