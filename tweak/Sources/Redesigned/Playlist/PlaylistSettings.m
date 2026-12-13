// The playlist page's switches, in Mod Settings while the redesign is on (Playlist.h): the same
// spotifyglass.redesign.playlist.* keys PlaylistHeader.x, PlaylistRows.x and PlaylistField.x read.
// The native look's playlist switches stay on their own page, Native/Playlist/PlaylistSettings.m.
#import "Settings/SGModPage.h"
#import "Playlist.h"

UIViewController *SGRPlaylistSettingsPage(void) {
    return [[SGModPage alloc] initWithTitle:@"Playlists" intro:SGRestartNote sections:@[
        SGSection(@"Header", @[
            SGChoiceRow(@"Header style", @"The Music app's header, or Spotify's own", SGRKeyPlaylistHeaderStyle,
                        @[@"Music app", @"Spotify"], 0),
            SGSwitchRow(@"Full screen cover", @"The cover across the top of the page", SGRKeyPlaylistFullCover),
            SGSwitchRow(@"Glass controls", @"The find field and its buttons in Liquid Glass", SGRKeyPlaylistGlassControls),
            SGOptionRow(@"Accent Play button", @"Play's glyph and word in the accent colour", SGRKeyPlaylistAccentPlay),
        ]),
        SGSection(@"Header text", @[
            SGHideRow(@"Creator and length", nil, SGRKeyPlaylistHideLine),
            SGHideRow(@"Creator picture", nil, SGRKeyPlaylistHideCreatorPicture),
            SGHideRow(@"Description", nil, SGRKeyPlaylistHideDescription),
        ]),
        SGSection(@"Tracks", @[
            SGOptionRow(@"Add, Edit, Sort and Mix buttons", @"Keep Spotify's pills over the tracks instead of on the ⋯ sheet",
                        SGRKeyPlaylistCurationPills),
            SGHideRow(@"Recommended songs", @"The extra songs Spotify puts under the tracks", SGRKeyPlaylistHideRecommended),
            SGOptionRow(@"Pull down to search", @"Open the search field by pulling the page down", SGRKeyPlaylistPullToFind),
        ]),
    ] footer:nil];
}
