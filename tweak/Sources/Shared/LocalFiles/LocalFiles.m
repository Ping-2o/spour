#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "LocalFiles.h"

// Every switch here is read once at launch, the way the rest of the mod's settings are.

BOOL SGLocalFilesOn(void) { return SGHidden(SGKeyLocalFiles); }
BOOL SGLocalFilesLibraryOn(void) { return SGLocalFilesOn() && SGEnabled(SGKeyLocalFilesLibrary); }
BOOL SGLocalFilesSearchOn(void) { return SGLocalFilesOn() && SGEnabled(SGKeyLocalFilesSearch); }
BOOL SGLocalFilesArtworkOn(void) { return SGLocalFilesOn() && SGEnabled(SGKeyLocalFilesArtwork); }
BOOL SGLocalFilesExplicitOn(void) { return SGLocalFilesOn() && SGEnabled(SGKeyLocalFilesExplicit); }
BOOL SGLocalFilesSuggestOn(void) { return SGLocalFilesOn() && SGEnabled(SGKeyLocalFilesSuggest); }
BOOL SGLocalFilesOpsOn(void) { return SGLocalFilesOn() && SGEnabled(SGKeyLocalFilesOps); }
BOOL SGLocalFilesDeferredOn(void) { return SGLocalFilesOn() && SGEnabled(SGKeyLocalFilesDeferred); }
BOOL SGLocalFilesAnimatedOfflineOn(void) { return SGLocalFilesOn() && SGEnabled(SGKeyLocalFilesAnimatedOffline); }
BOOL SGLocalFilesStoresSizedOn(void) { return SGLocalFilesOn() && SGEnabled(SGKeyLocalFilesStoresSized); }

NSInteger SGLocalFilesSort(void) {
    NSInteger sort = SGInt(SGKeyLocalFilesSort, 0);
    return sort >= 0 && sort <= 3 ? sort : 0;
}

SGModSection *SGLocalFilesSection(void) {
    SGModRow *master = SGOptionRow(@"Local files", @"Songs in On My iPhone › Spotify, with their tags and artwork.", SGKeyLocalFiles);
    master.changed = ^(BOOL on) { if (on) SGMigrateKey(SGKeyLocalFilesStoresSizedWas, SGKeyLocalFilesStoresSized); };

    SGModRow *library = SGSwitchRow(@"In the Library", @"The local songs on the Library tab.", SGKeyLocalFilesLibrary);
    library.visible = ^BOOL { return SGLocalFilesOn(); };
    SGModRow *sort = SGChoiceRow(@"Sort", nil, SGKeyLocalFilesSort, @[@"Title", @"Artist", @"Album", @"Recently added"], 0);
    sort.visible = library.visible;
    SGModRow *search = SGSwitchRow(@"Search", @"Local songs in the Search tab's results.", SGKeyLocalFilesSearch);
    search.visible = library.visible;
    SGModRow *artwork = SGSwitchRow(@"Artwork", @"Cover art from the files' tags.", SGKeyLocalFilesArtwork);
    artwork.visible = library.visible;
    SGModRow *explicit = SGSwitchRow(@"Explicit marks", @"An explicit badge on the songs tagged as explicit.", SGKeyLocalFilesExplicit);
    explicit.visible = library.visible;
    SGModRow *suggest = SGSwitchRow(@"Suggest matches", @"Look songs up on Apple Music when their tags are missing.", SGKeyLocalFilesSuggest);
    suggest.visible = library.visible;
    SGModRow *apply = SGSwitchRow(@"Apply matches", @"Write a suggested match's tags into the file.", SGKeyLocalFilesApply);
    apply.visible = suggest.visible;
    SGModRow *ops = SGSwitchRow(@"File actions", @"Move, rename and delete songs and folders.", SGKeyLocalFilesOps);
    ops.visible = library.visible;
    SGModRow *deferred = SGSwitchRow(@"Reload while playing", @"Rescan after a file changes, once playback settles.", SGKeyLocalFilesDeferred);
    deferred.visible = library.visible;
    SGModRow *animated = SGSwitchRow(@"Animated offline", @"The animated offline mark while a local song has no file.", SGKeyLocalFilesAnimatedOffline);
    animated.visible = library.visible;
    SGModRow *sized = SGSwitchRow(@"Store sizes", @"Show how much room the songs take on the Store page.", SGKeyLocalFilesStoresSized);
    sized.visible = library.visible;
    SGModRow *filter = SGSwitchRow(@"Filter chips", @"Spotify's filter chips on the Library tab.", SGKeyLibraryFilter);
    filter.visible = library.visible;

    return SGNotedSection(@"Local files", @[master, library, sort, search, artwork, explicit, suggest, apply, ops, deferred, animated, sized, filter],
                          @"Files in On My iPhone › Spotify, in the Files app. Editing a song's tags rewrites the file in place.");
}

UIViewController *SGLocalFilesSettingsPage(void) {
    return [[SGModPage alloc] initWithTitle:@"Local files" intro:SGRestartNote
                                  sections:@[ SGLocalFilesSection() ] footer:nil];
}
