// The Song Recognition page's rows. The keys and their defaults live in SongRecognition.h; the
// page that shows them is Redesigned/SongRecognition, since the orb and the find list are the
// redesign's UI.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "SGSongFind.h"
#import "SongRecognition.h"

static NSArray<NSNumber *> *dayChoices(void) {
    return @[@1, @3, @7, @14, @30];
}

static NSString *dayName(NSInteger days) {
    return days == 1 ? @"1 Day" : [NSString stringWithFormat:@"%ld Days", (long)days];
}

static void confirm(NSString *title, NSString *message, NSString *action, void (^run)(void)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:action style:UIAlertActionStyleDestructive handler:^(UIAlertAction *_) { run(); }]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static NSInteger recordingsOnDisk(void) {
    NSInteger count = 0;
    for (SGSongFind *find in SGSongRecognitionFinds()) {
        if ([NSFileManager.defaultManager fileExistsAtPath:find.audioURL.path]) count++;
    }
    return count;
}

static void deleteRecordings(void) {
    NSInteger count = 0;
    for (SGSongFind *find in SGSongRecognitionFinds()) {
        if ([NSFileManager.defaultManager removeItemAtURL:find.audioURL error:nil]) count++;
    }
    NSString *done = count == 1 ? @"1 recording was deleted from this iPhone."
                                : [NSString stringWithFormat:@"%ld recordings were deleted from this iPhone.", (long)count];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Recordings deleted" message:done
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void chooseDays(void) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Delete Recordings After"
                                                                   message:@"Songs you found stay in Previous Finds."
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    for (NSNumber *days in dayChoices()) {
        [sheet addAction:[UIAlertAction actionWithTitle:dayName(days.integerValue) style:UIAlertActionStyleDefault handler:^(UIAlertAction *_) {
            SGSongRecognitionSetKeepDays(days.integerValue);
            SGSongRecognitionSweepRecordings();
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:sheet animated:YES completion:nil];
}

NSArray<SGModRow *> *SGSongRecognitionRows(void) {
    SGModRow *save = SGOptionRow(@"Save Recordings on This iPhone", @"Keep the audio of each try, private to this phone",
                                SGSongRecognitionKeySaveRecordings);
    SGModRow *keep = SGStatActionRow(@"Delete Recordings After", @"Older recordings go; the finds stay",
                                     ^NSString *{ return dayName(SGSongRecognitionKeepDays()); }, ^{ chooseDays(); });
    SGModRow *erase = SGStatActionRow(@"Delete All Recordings", @"The audio of every try, kept or not",
                                      ^NSString *{
        NSInteger count = recordingsOnDisk();
        return count == 1 ? @"1 recording" : [NSString stringWithFormat:@"%ld recordings", (long)count];
    }, ^{
        confirm(@"Delete All Recordings", @"Every recording will be deleted from this iPhone. Songs you found stay in Previous Finds.",
                @"Delete", ^{ deleteRecordings(); });
    });
    SGModRow *sync = SGOptionRow(@"Sync Lyrics Automatically", @"Keep matching the lyrics while the song plays",
                                 SGSongRecognitionKeyAutoSync);
    SGModRow *lyrics = SGSwitchRow(@"Synced Lyrics After a Match", @"Follow the recording with the lyrics",
                                   SGSongRecognitionKeyLyrics);
    SGModRow *haptic = SGSwitchRow(@"Haptic on Match", @"A tap when a song is found", SGSongRecognitionKeyHaptic);
    SGModRow *autoPlay = SGOptionRow(@"Play from Here Automatically", @"Start the song after it is found",
                                     SGSongRecognitionKeyAutoPlay);
    SGModRow *clear = SGActionRow(@"Clear Previous Finds", @"Every song and every recording", ^{
        confirm(@"Clear Previous Finds", @"Every song found and every recording will be removed from this iPhone.",
                @"Clear", ^{ SGSongRecognitionClearFinds(); });
    });
    return @[save, keep, erase, sync, lyrics, haptic, autoPlay, clear];
}
