#import "SGStatsHistoryPage.h"
#import "SGStatsStore.h"
#import "SGStatsTally.h"
#import "SGStatsImportPicker.h"
#import "SGStatsDocument.h"
#import "Stats.h"
#import "Settings/SGPageStyle.h"

static void showAlert(NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static NSString *dateText(int64_t epoch) {
    if (!epoch) return @"Nothing yet";
    NSDateFormatter *format = [NSDateFormatter new];
    format.dateStyle = NSDateFormatterMediumStyle;
    format.timeStyle = NSDateFormatterShortStyle;
    return [format stringFromDate:[NSDate dateWithTimeIntervalSince1970:epoch]];
}

@implementation SGStatsHistoryPage

- (instancetype)init {
    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];
    [sections addObject:SGSection(nil, @[ SGSwitchRow(@"Keep listening history", @"A song counts once 30 seconds of it have played, or half of a shorter one", SGKeyStats) ])];

    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    [rows addObject:SGStatRow(@"Plays kept", ^NSString *{ return @(SGStatsStore.shared.count).stringValue; })];
    [rows addObject:SGStatRow(@"First play", ^NSString *{ return dateText(SGStatsStore.shared.firstPlay); })];
    [sections addObject:SGSection(nil, rows)];

    SGModRow *zip = SGActionRow(@"Import Spotify data", @"The zip, or the JSON files in it", ^{ [self importCopies:YES]; });
    zip.symbol = @"square.and.arrow.down";
    SGModRow *folder = SGActionRow(@"Import a folder", @"The folder Files unzips Spotify's data to", ^{ [self importCopies:NO]; });
    folder.symbol = @"folder";
    SGModRow *export = SGActionRow(@"Export history", @"What is kept, as one JSON file", ^{ [self exportHistory]; });
    export.symbol = @"square.and.arrow.up";
    SGModRow *clear = SGActionRow(@"Clear history", @"Every play kept on this iPhone is deleted", ^{ [self clearHistory]; });
    clear.color = SGRed();
    clear.symbol = @"trash";
    [sections addObject:SGSection(nil, @[ zip, folder, export, clear ])];

    NSString *footer = @"Plays are kept on this iPhone only and never sent anywhere. Import takes Spotify's Extended streaming history, as its .zip or the folder Files unzips it to, and files from Export history. Ask Spotify for yours on the privacy page at https://www.spotify.com/account/privacy/";
    return [super initWithTitle:@"Listening history" intro:nil sections:sections footer:footer];
}

- (void)importCopies:(BOOL)copies {
    [SGStatsImportPicker presentFrom:SGTopController() copies:copies picked:^(NSArray<SGStatsDocument *> *documents) {
        if (!documents.count) return;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            SGStatsTally *tally = [SGStatsStore.shared importDocuments:documents];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (tally.imported > 0) {
                    showAlert(@"History imported", [NSString stringWithFormat:@"Imported %lld plays.\n%lld already there · %lld shorter than 30 s · %lld unreadable", tally.imported, tally.already, tally.shorter, tally.unreadable + tally.failed]);
                } else if (tally.read == 0) {
                    showAlert(@"Nothing imported", @"No Spotify listening history was found in what was picked.");
                } else {
                    showAlert(@"Nothing imported", [NSString stringWithFormat:@"%lld already there · %lld shorter than 30 s · %lld unreadable", tally.already, tally.shorter, tally.unreadable + tally.failed]);
                }
                [self.tableView reloadData];
            });
        });
    }];
}

- (void)exportHistory {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *problem = nil;
        NSURL *file = [SGStatsStore.shared exportToFolder:SGStatsFolder() error:&problem];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!file) {
                showAlert(@"Export failed", problem.localizedDescription ?: @"The history could not be written.");
                return;
            }
            UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[ file ] applicationActivities:nil];
            [SGTopController() presentViewController:share animated:YES completion:nil];
        });
    });
}

- (void)clearHistory {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Clear listening history?" message:@"Every play kept on this iPhone is deleted. This can't be undone." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Clear" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [SGStatsStore.shared clear];
        [self.tableView reloadData];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end
