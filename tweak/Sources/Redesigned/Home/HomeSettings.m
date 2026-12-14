// The redesign's Home settings: the switches HomeSections.x, HomeFriday.m, HomeTiles.m, HomeHero.m and
// HomePreview.m read. Every one applies after a restart, since the hooks read them at launch.
//
// The top of the page is SGRHomePreviewCard, a small drawing of Home (HomePreview.h) built from the
// same keys: it is drawn once when the page opens, so a switch just flipped is seen on the next visit.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Home.h"
#import "HomeKeys.h"
#import "HomeHero.h"
#import "HomePreview.h"

// The shelves "Top picks from" cycles through: the keys SGRHomeSectionReader produces.
static NSArray<NSString *> *shelfKeys(void) {
    return @[@"toppicks", @"jumpbackin", @"recents", @"yourplaylists", @"recentlyplayed"];
}

static NSArray<NSString *> *shelfNames(void) {
    return @[@"Top picks", @"Jump back in", @"Recents", @"Your playlists", @"Recently played"];
}

static NSString *shelfValue(void) {
    NSString *key = [SGRHomeHero shelfKey];
    NSUInteger index = [shelfKeys() indexOfObject:key];
    return index == NSNotFound ? key : shelfNames()[index];
}

static void cycleShelf(void) {
    NSString *key = [SGRHomeHero shelfKey];
    NSUInteger index = [shelfKeys() indexOfObject:key];
    index = (index == NSNotFound ? 0 : index + 1) % shelfKeys().count;
    [NSUserDefaults.standardUserDefaults setObject:shelfKeys()[index] forKey:SGRHomeTopPicksSection];
}

// The pace the hero's colour changes at: Chroma's three choices.
static NSArray<NSString *> *speedNames(void) {
    return @[@"Slow", @"Normal", @"Fast"];
}

static NSString *speedValue(void) {
    NSInteger speed = SGInt(SGRHomeSongColorSpeed, 1);
    return speedNames()[(NSUInteger)MIN(MAX(speed, 0), 2)];
}

static void cycleSpeed(void) {
    NSInteger speed = (SGInt(SGRHomeSongColorSpeed, 1) + 1) % 3;
    [NSUserDefaults.standardUserDefaults setInteger:speed forKey:SGRHomeSongColorSpeed];
}

UIViewController *SGRHomeSettingsPage(void) {
    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Home" intro:SGRestartNote sections:@[
        SGSection(@"Home", @[
            SGHideRow(@"Podcasts and audiobooks", @"Shelf, episodes and shows off Home", SGRHomeHidePodcasts),
            SGOptionRow(@"Video and playlist previews", @"Keep the preview cards Home sends", SGRHomeShowPreviews),
            SGOptionRow(@"Song suggestions", @"Keep the suggestions shelf Home sends", SGRHomeShowSuggestions),
            SGHideRow(@"Shortcuts grid", nil, SGRHomeHideShortcuts),
            SGHideRow(@"DJ card", nil, SGRHomeHideDJ),
            SGHideRow(@"Friday shelves", nil, SGRHomeHideFriday),
        ]),
        SGSection(@"Top picks", @[
            SGOptionRow(@"Top picks hero", @"A carousel over one Home shelf", SGRHomeTopPicks),
            SGSwitchRow(@"Colour behind Top picks", @"The centred cover's colour under the hero", SGRHomeTopPicksColor),
            SGOptionRow(@"Mirror covers", @"Flip the hero's artwork", SGRHomeMirror),
            SGOptionRow(@"Keep the last shelf", @"Show the old picks while the next loads", SGRHomeSnapshot),
            SGStatActionRow(@"Top picks from", @"Which shelf feeds the hero", ^NSString *{ return shelfValue(); }, ^{ cycleShelf(); }),
        ]),
        SGSection(@"Song colours", @[
            SGOptionRow(@"Song colours on Home", @"The cover's colour behind Top picks", SGRHomeSongColor),
            SGStatActionRow(@"Movement speed", @"How fast the colour changes", ^NSString *{ return speedValue(); }, ^{ cycleSpeed(); }),
            SGOptionRow(@"Pulse to the beat", @"Let the colour breathe", SGRHomeSongColorPulse),
        ]),
        SGSection(@"Shortcuts", @[
            SGOptionRow(@"Shortcuts in Liquid Glass", @"Tiles on glass tinted by their covers", SGRHomeGlassShortcuts),
        ]),
    ] footer:nil];

    CGFloat width = UIScreen.mainScreen.bounds.size.width;
    SGRHomePreviewCard *preview = [[SGRHomePreviewCard alloc] initWithFrame:CGRectMake(0, 0, width, [SGRHomePreviewCard heightForWidth:width])];
    [preview layoutFeed:NO];
    [page loadViewIfNeeded];
    page.tableView.tableHeaderView = preview;
    return page;
}
