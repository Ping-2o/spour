// Mod Settings > Ambient sounds: the switches the feature reads at launch, the sleep timer's fade,
// and the sounds and scenes with what is on the phone and a download for each. The mixer itself is
// the redesign's (Redesigned/Ambient), opened from here.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Ambient/SGAmbient.h"
#import "Shared/Ambient/SGAmbientLibrary.h"
#import "Redesigned/Ambient/SGRAmbientView.h"
#import "App/Pages.h"

@interface SGAmbientSoundsPageController : SGModPage
@end

@implementation SGAmbientSoundsPageController {
    NSString *_signature;
    BOOL _pending;
}

- (instancetype)init {
    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];
    SGAmbientLibrary *library = [SGAmbientLibrary shared];

    SGModRow *open = SGActionRow(@"Open mixer", @"Rain, fire, the sea and more, beside your music", ^{
        if (SGRedesignAvailable()) SGRAmbientPresent(SGAmbientHostSheet);
        else {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Ambient sounds"
                message:@"The mixer is part of the redesigned look, which needs iOS 26." preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            [SGTopController() presentViewController:alert animated:YES completion:nil];
        }
    });
    [sections addObject:SGSection(nil, @[SGWithSymbol(open, @"waveform")])];

    [sections addObject:SGSection(@"In the app", @[
        SGSwitchRow(@"Switch in the player", @"An Ambient button in the player's ⋯ menu", SGKeyAmbientPlayerSwitch),
        SGSwitchRow(@"Home card", @"A card on Home that starts a scene", SGKeyAmbientHomeCard),
        SGSwitchRow(@"Lower during loud music", @"The mix ducks under what is playing", SGKeyAmbientDuck),
        SGSwitchRow(@"Pause for podcasts", @"Speech pauses the mix", SGKeyAmbientPodcastPause),
    ])];

    [sections addObject:SGSection(@"Sleep timer", @[
        SGChoiceRow(@"Fade out", @"How long the timer takes to fade", SGKeyAmbientTimerFade,
            @[@"10 seconds", @"30 seconds", @"1 minute", @"5 minutes"], 0),
    ])];

    NSMutableArray<SGModRow *> *soundRows = [NSMutableArray array];
    for (SGAmbientCatalogSound *sound in library.sounds) {
        SGModRow *row = SGActionRow(sound.name, nil, ^{ [[SGAmbientLibrary shared] downloadSound:sound]; });
        row.symbol = @"waveform";
        row.value = ^{
            SGAmbientLibrary *current = [SGAmbientLibrary shared];
            SGAmbientCatalogSound *one = [current soundWithID:sound.identifier];
            if (!one) return @"";
            if ([current soundReady:one]) return @"Downloaded";
            float progress = [current progressForSound:one];
            return progress > 0 ? [NSString stringWithFormat:@"%d%%", (int)lroundf(progress * 100)] : @"Not downloaded";
        };
        row.progress = ^{
            SGAmbientLibrary *current = [SGAmbientLibrary shared];
            SGAmbientCatalogSound *one = [current soundWithID:sound.identifier];
            return one ? (double)[current progressForSound:one] : 0;
        };
        row.refreshOn = SGAmbientLibraryDidChangeNotification;
        [soundRows addObject:row];
    }
    if (soundRows.count) [sections addObject:SGSection(@"Sounds", soundRows)];
    else [sections addObject:SGSection(@"Sounds", @[SGStatRow(@"Nothing in the catalog yet", ^{ return @""; })])];

    NSMutableArray<SGModRow *> *sceneRows = [NSMutableArray array];
    for (SGAmbientCatalogScene *scene in library.scenes) {
        SGModRow *row = SGActionRow(scene.name, scene.line, ^{ [[SGAmbientLibrary shared] downloadScene:scene]; });
        row.symbol = scene.glyph ?: @"square.grid.2x2";
        row.value = ^{
            SGAmbientLibrary *current = [SGAmbientLibrary shared];
            SGAmbientCatalogScene *one = [current sceneWithID:scene.identifier];
            if (!one) return @"";
            if ([current sceneReady:one]) return @"Downloaded";
            float progress = [current progressForScene:one];
            return progress > 0 ? [NSString stringWithFormat:@"%d%%", (int)lroundf(progress * 100)] : @"Not downloaded";
        };
        row.progress = ^{
            SGAmbientLibrary *current = [SGAmbientLibrary shared];
            SGAmbientCatalogScene *one = [current sceneWithID:scene.identifier];
            return one ? (double)[current progressForScene:one] : 0;
        };
        row.refreshOn = SGAmbientLibraryDidChangeNotification;
        [sceneRows addObject:row];
    }
    if (sceneRows.count) [sections addObject:SGSection(@"Scenes", sceneRows)];

    SGModRow *downloadAll = SGActionRow(@"Download all", @"Every sound and scene, for offline", ^{ [[SGAmbientLibrary shared] downloadAll]; });
    downloadAll.symbol = @"arrow.down.circle";
    SGModRow *storage = SGStatRow(@"Storage used", ^{
        return [NSByteCountFormatter stringFromByteCount:(long long)[SGAmbientLibrary shared].bytesOnDisk countStyle:NSByteCountFormatterCountStyleFile];
    });
    SGModRow *remove = SGActionRow(@"Delete downloads", @"The sounds stay in the catalog", ^{
        SGAmbientLibrary *current = [SGAmbientLibrary shared];
        for (SGAmbientCatalogScene *scene in current.scenes) [current deleteScene:scene];
        for (SGAmbientCatalogSound *sound in current.sounds) [current deleteSound:sound];
    });
    remove.symbol = @"trash";
    remove.color = [UIColor colorWithRed:1 green:0.35 blue:0.35 alpha:1];
    [sections addObject:SGSection(@"Storage", @[downloadAll, storage, remove])];

    return [super initWithTitle:@"Ambient sounds" intro:@"The mixer is the redesign's. The switches here are read at launch." sections:sections
                         footer:@"Sounds play offline once downloaded, and the mix keeps its place between launches."];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(libraryChanged) name:SGAmbientLibraryDidChangeNotification object:nil];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    [NSNotificationCenter.defaultCenter removeObserver:self name:SGAmbientLibraryDidChangeNotification object:nil];
}

- (void)libraryChanged {
    if (_pending) return;
    _pending = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_pending = NO;
        NSString *signature = [NSString stringWithFormat:@"%llu", [SGAmbientLibrary shared].bytesOnDisk];
        if ([signature isEqualToString:self->_signature]) return;
        self->_signature = signature;
        [self.tableView reloadData];
    });
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)tableView trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView cellForRowAtIndexPath:indexPath];
    NSString *title = cell.textLabel.text;
    SGAmbientCatalogSound *match = nil;
    for (SGAmbientCatalogSound *sound in [SGAmbientLibrary shared].sounds) if ([sound.name isEqualToString:title]) match = sound;
    if (!match) return nil;
    UIContextualAction *delete = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Delete"
        handler:^(UIContextualAction *action, UIView *source, void (^completion)(BOOL)) {
            [[SGAmbientLibrary shared] deleteSound:match];
            completion(YES);
        }];
    delete.image = [UIImage systemImageNamed:@"trash"];
    return [UISwipeActionsConfiguration configurationWithActions:@[delete]];
}

@end

UIViewController *SGAmbientSettingsPage(void) {
    return [[SGAmbientSoundsPageController alloc] init];
}
