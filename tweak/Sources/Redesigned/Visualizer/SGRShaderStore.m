#import "SGRShaderStore.h"
#import "SGRShaderPicker.h"
#import "Shared/Visualizer/Visualizer.h"
#import "Shared/Visualizer/ShaderImages.h"
#import "Shared/Shader/SGShaderCatalog.h"
#import "Settings/SGPageStyle.h"
#import "VisualizerKeys.h"
#import "Core/SGCore.h"

static id<SGRShaderStoreServer> SGRShaderServer;

@implementation SGRShaderStore {
    BOOL _mine;
    NSString *_startQuery;
}

- (instancetype)init { return [self initOnMine:NO]; }

- (instancetype)initOnMine:(BOOL)mine {
    _mine = mine;
    NSMutableArray<SGModSection *> *sections = [NSMutableArray array];
    SGModRow *all = SGPageRow(@"Browse shaders", ^UIViewController *{
        return [[SGRShaderPicker alloc] initWithSource:@"All" edit:NO];
    });
    all.value = ^NSString *{ return [NSString stringWithFormat:@"%lu", (unsigned long)SGVisualizerList(SGKeyVisualizerRecent).count]; };
    SGModRow *recent = SGPageRow(@"Recent", ^UIViewController *{
        return [[SGRShaderPicker alloc] initWithSource:@"Recent" edit:NO];
    });
    recent.value = ^NSString *{ return [NSString stringWithFormat:@"%lu", (unsigned long)SGVisualizerList(SGKeyVisualizerRecent).count]; };
    SGModRow *bar = SGPageRow(@"Tab bar shader", ^UIViewController *{
        SGRShaderPicker *picker = [[SGRShaderPicker alloc] initWithSource:@"Tab bar" edit:NO];
        picker.catalogKind = @"bar";
        picker.selection = ^NSString *{ return SGRBarShaderID(); };
        picker.chosen = ^(NSString *identifier) { SGRSetBarShaderID(identifier); };
        return picker;
    });
    bar.value = ^NSString *{
        SGShaderEntry *entry = [SGShaderCatalog.sharedCatalog entryNamed:SGRBarShaderID()];
        return entry.displayName ?: entry.name ?: @"Waveform";
    };
    [sections addObject:SGSection(@"Shaders", @[all, recent, bar])];

    SGModRow *favourites = SGPageRow(@"Favourites", ^UIViewController *{
        return [[SGRShaderPicker alloc] initWithSource:@"Favourites" edit:YES];
    });
    favourites.value = ^NSString *{ return [NSString stringWithFormat:@"%lu", (unsigned long)SGVisualizerList(SGKeyVisualizerFavourites).count]; };
    NSMutableArray<SGModRow *> *collectionRows = [NSMutableArray arrayWithObject:favourites];
    for (NSString *name in SGVisualizerCollectionNames()) {
        SGModRow *row = SGPageRow(name, ^UIViewController *{
            return [[SGRShaderPicker alloc] initWithSource:name edit:YES];
        });
        row.value = ^NSString *{ return [NSString stringWithFormat:@"%lu", (unsigned long)SGVisualizerCollectionShaders(name).count]; };
        [collectionRows addObject:row];
    }
    [sections addObject:SGNotedSection(@"Collections", collectionRows, @"A collection is a list of shaders you keep together.")];

    SGModRow *workshop = SGActionRow(@"Workshop", nil, ^{
        if (!SGRShaderServer) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Workshop"
                message:@"The Workshop needs chroma.pw, which this build has no connection to. Shaders you keep locally are in Browse shaders and Collections."
                preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            [SGTopController() presentViewController:alert animated:YES completion:nil];
            return;
        }
        [SGRShaderServer fetchShadersForQuery:@"" page:0 done:^(NSArray<NSDictionary *> *shaders, NSString *error) {
            if (error.length) SGLog(@"workshop: %@", error);
        }];
    });
    workshop.value = ^NSString *{ return SGRShaderServer ? @"Connected" : @"Needs chroma.pw"; };
    workshop.symbol = @"cloud";

    SGModRow *images = SGActionRow(@"Shader images", @"The downloaded pictures the shaders sample", ^{
        NSDictionary *kept = SGShaderImages();
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Shader images"
            message:[NSString stringWithFormat:@"%lu images are kept for the shaders.", (unsigned long)kept.count]
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Clear" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
            SGSetShaderImages(@{});
            [NSFileManager.defaultManager removeItemAtPath:SGShaderImageCacheDirectory() error:nil];
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Done" style:UIAlertActionStyleCancel handler:nil]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });
    images.value = ^NSString *{ return [NSString stringWithFormat:@"%lu", (unsigned long)SGShaderImages().count]; };

    SGModSection *docs = SGSection(@"More", @[
        workshop,
        images,
        SGActionRow(@"Shader documentation", @"chroma.pw/shaders/docs", ^{
            SGOpenURL(@"https://chroma.pw/shaders/docs");
        }),
    ]);
    [sections addObject:docs];
    return [super initWithTitle:_mine ? @"My shaders" : @"Shaders" intro:nil sections:sections footer:nil];
}

- (void)setStartingQuery:(NSString *)query { _startQuery = [query copy]; }

+ (id<SGRShaderStoreServer>)server { return SGRShaderServer; }
+ (void)setServer:(id<SGRShaderStoreServer>)server { SGRShaderServer = server; }
@end
