// The Now playing page of the redesign, under Player (App/Pages.m puts it there): the bar and the
// player behind it.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "NowPlayingBar.h"
#import "Redesigned/Player/Player.h"
#import "Redesigned/Player/PlayerMini.h"
#import "Redesigned/Player/PlayerStage.h"
#import "Redesigned/Player/PlayerAdjust.h"
#import "Redesigned/Player/PlayerUpNext.h"
#import "Redesigned/Player/PlayerVolume.h"

static SGModRow *miniTopRow(void) {
    SGRPlayerSpotifyTopRow *row = [SGRPlayerSpotifyTopRow new];
    row.title = @"Now playing bar";
    return row;
}

UIViewController *SGRNowPlayingBarSettingsPage(void) {
    return [[SGModPage alloc] initWithTitle:@"Now playing" intro:SGRestartNote sections:@[
        SGSection(nil, @[
            SGHideRow(@"Hide the device button", nil, SGRHideBarConnect),
        ]),
        SGSection(nil, @[
            SGSwitchRow(@"Moving background", nil, SGRKeyPlayerMotion),
        ]),
        SGSection(@"Mini player", @[
            miniTopRow(),
            SGOptionRow(@"Mini player", @"The mod's own capsule over the bar", SGRKeyMiniPlayer),
            SGChoiceRow(@"Artists", @"Which artists the mini player names", SGRKeyMiniArtists,
                        @[@"Main artist", @"Every artist", @"None"], 0),
            SGOptionRow(@"Square cover", @"The cover drawn square instead of rounded", SGRKeyMiniSquareArtwork),
            SGSwitchRow(@"Drag to open", @"Pull up on the bar to open the player", SGRKeyDragOpen),
        ]),
        SGSection(@"Player", @[
            SGPageRow(@"Adjust player", ^{ return [SGRPlayerAdjustPage page]; }),
            SGSwitchRow(@"Stage thumb", @"A thumbnail on the cover opens the lyrics stage; hold it for the mixer", SGRKeyStageThumb),
            SGSwitchRow(@"Up next page", @"The queue button opens the mod's up next page", SGRKeyUpNext),
            SGOptionRow(@"Volume slider", @"A volume row above the player's footer", SGRKeyVolumeSlider),
        ]),
    ] footer:nil];
}
