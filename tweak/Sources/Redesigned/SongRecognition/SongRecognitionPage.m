#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/SongRecognition/SongRecognition.h"
#import "SGSongRecognitionController.h"
#import "SongRecognitionPage.h"

static void openRecognition(UIViewController *from) {
    SGSongRecognitionController *controller = [[SGSongRecognitionController alloc] initWithSource:from.view];
    [from presentViewController:controller animated:YES completion:nil];
}

UIViewController *SGSongRecognitionSettingsPage(void) {
    SGModRow *listen = SGWithSymbol(SGActionRow(@"Listen Now", @"Find the song playing around you", ^{
        openRecognition(SGTopController());
    }), @"waveform");
    SGModSection *head = SGSection(nil, @[listen]);
    // The shared rows in their own order: the recordings, then what happens after a match, then the
    // two destructive actions at the bottom.
    NSArray<SGModRow *> *rows = SGSongRecognitionRows();
    SGModSection *settings = SGSection(@"Song Recognition", rows);
    return [[SGModPage alloc] initWithTitle:@"Song Recognition"
                                      intro:SGRestartNote
                                   sections:@[head, settings]
                                     footer:@"The orb listens through the microphone, and Spotify pauses while it does. Shazam names the song; the lyrics come from Spotify and follow the recording."];
}
