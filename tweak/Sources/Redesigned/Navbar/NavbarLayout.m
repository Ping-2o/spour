// The saved composition of the redesign's bar, as NSUserDefaults property lists, apart from the native look's.
#import "Navbar.h"
#import "BarModel.h"
#import "Shared/Navigation/Links.h"

NSString *const SGRNavbarID = @"id";
NSString *const SGRNavbarTitle = @"title";
NSString *const SGRNavbarURI = @"uri";
NSString *const SGRNavbarIcon = @"icon";
NSString *const SGRNavbarHidden = @"hidden";
NSString *const SGRNavbarSymbol = @"symbol";
NSString *const SGRNavbarCompact = @"compact";
NSString *const SGRNavbarRemoved = @"removed";

static NSString *const kNavbarLayout = @"spotifyglass.redesign.navbar.layout";
static NSString *const kNavbarStock = @"spotifyglass.redesign.navbar.stock";

// Only property list types go in, so a corrupt read cannot be anything but an array of dictionaries.
static NSArray *listOfKind(NSString *key, Class kind) {
    NSArray *list = [NSUserDefaults.standardUserDefaults arrayForKey:key];
    for (id item in list) if (![item isKindOfClass:kind]) return @[];
    return list ?: @[];
}

NSArray<NSDictionary *> *SGRNavbarLayout(void) {
    return listOfKind(kNavbarLayout, NSDictionary.class);
}

void SGRSetNavbarLayout(NSArray<NSDictionary *> *layout) {
    [NSUserDefaults.standardUserDefaults setObject:layout ?: @[] forKey:kNavbarLayout];
}

NSArray<NSString *> *SGRNavbarStock(void) {
    return listOfKind(kNavbarStock, NSString.class);
}

void SGRSetNavbarStock(NSArray<NSString *> *stock) {
    [NSUserDefaults.standardUserDefaults setObject:stock ?: @[] forKey:kNavbarStock];
}

// The list the Navbar page edits: the saved order first, then every tab of Spotify's it does not
// name, in Spotify's order. Entries for tabs Spotify no longer has drop out.
NSMutableArray<NSMutableDictionary *> *SGRNavbarEntries(void) {
    NSArray<NSString *> *stock = SGRNavbarStock();
    NSMutableArray<NSMutableDictionary *> *entries = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSDictionary *entry in SGRNavbarLayout()) {
        NSString *ident = entry[SGRNavbarID];
        if (![ident isKindOfClass:NSString.class] || [seen containsObject:ident]) continue;
        if (!entry[SGRNavbarURI] && ![stock containsObject:ident]) continue;
        [seen addObject:ident];
        [entries addObject:[entry mutableCopy]];
    }
    for (NSString *ident in stock) {
        if ([seen containsObject:ident]) continue;
        NSUInteger index = (NSUInteger)[stock indexOfObject:ident];
        NSDictionary *prefs = SGRTabPreferences(index);
        NSMutableDictionary *entry = [@{SGRNavbarID: ident, SGRNavbarTitle: prefs[SGRNavbarTitle] ?: ident} mutableCopy];
        if ([prefs[SGRNavbarIcon] isKindOfClass:NSString.class]) entry[SGRNavbarIcon] = prefs[SGRNavbarIcon];
        if ([prefs[SGRNavbarSymbol] boolValue]) entry[SGRNavbarSymbol] = @YES;
        if ([prefs[SGRNavbarCompact] boolValue]) entry[SGRNavbarCompact] = @YES;
        [entries addObject:entry];
    }
    return entries;
}

NSURL *SGRNavbarTabURL(NSString *uri) {
    NSURL *url = SGSpotifyURIFromText(uri);
    if ([url.absoluteString isEqualToString:@"spotify:collection:playlists"]) return [NSURL URLWithString:@"spotify:playlists"];
    return url;
}

// What "Add a tab" offers: URIs Spotify's own router resolves to a page of its own, each with the
// name of the SPTEncoreIcon class method that draws its glyph. Playlists was spotify:collection:playlists
// until 0.20, which 9.1.78 knows only from its old iPad sidebar table and has no handler for (#66);
// spotify:playlists is the form its collection URI parser lists, next to spotify:playlists:by-you.
// The picker still asks the dispatcher about each one and leaves out what it has nowhere to send.
NSArray<NSDictionary *> *SGRTabPresets(void) {
    return @[
        @{SGRNavbarTitle: @"Home", SGRNavbarURI: @"spotify:home", SGRNavbarIcon: @"home"},
        @{SGRNavbarTitle: @"Search", SGRNavbarURI: @"spotify:search", SGRNavbarIcon: @"search"},
        @{SGRNavbarTitle: @"Your Library", SGRNavbarURI: @"spotify:collection", SGRNavbarIcon: @"collection"},
        @{SGRNavbarTitle: @"Liked Songs", SGRNavbarURI: @"spotify:collection:tracks", SGRNavbarIcon: @"heart"},
        @{SGRNavbarTitle: @"Playlists", SGRNavbarURI: @"spotify:playlists", SGRNavbarIcon: @"playlist"},
        @{SGRNavbarTitle: @"Albums", SGRNavbarURI: @"spotify:collection:albums", SGRNavbarIcon: @"album"},
        @{SGRNavbarTitle: @"Artists", SGRNavbarURI: @"spotify:collection:artists", SGRNavbarIcon: @"artist"},
        @{SGRNavbarTitle: @"Podcasts", SGRNavbarURI: @"spotify:collection:podcasts", SGRNavbarIcon: @"podcasts"},
        @{SGRNavbarTitle: @"Audiobooks", SGRNavbarURI: @"spotify:collection:audiobooks", SGRNavbarIcon: @"audiobook"},
        @{SGRNavbarTitle: @"Downloads", SGRNavbarURI: @"spotify:collection:downloads", SGRNavbarIcon: @"downloaded"},
        @{SGRNavbarTitle: @"Your Episodes", SGRNavbarURI: @"spotify:collection:your-episodes", SGRNavbarIcon: @"bookmark"},
        @{SGRNavbarTitle: @"Browse", SGRNavbarURI: @"spotify:browse", SGRNavbarIcon: @"browse"},
        @{SGRNavbarTitle: @"New Releases", SGRNavbarURI: @"spotify:new-releases", SGRNavbarIcon: @"star"},
        @{SGRNavbarTitle: @"Made For You", SGRNavbarURI: @"spotify:made-for-you", SGRNavbarIcon: @"user"},
        @{SGRNavbarTitle: @"Concerts", SGRNavbarURI: @"spotify:concerts", SGRNavbarIcon: @"events"},
        @{SGRNavbarTitle: @"Queue", SGRNavbarURI: @"spotify:now-playing:queue", SGRNavbarIcon: @"queue"},
        @{SGRNavbarTitle: @"Create", SGRNavbarURI: @"spotify:create-menu", SGRNavbarIcon: @"plus"},
    ];
}

SGRBarLayout *SGRNavbarBarLayout(void) {
    NSMutableArray<NSString *> *tabs = [NSMutableArray array];
    for (NSDictionary *entry in SGRNavbarEntries()) {
        if ([entry[SGRNavbarHidden] boolValue]) continue;
        NSString *ident = entry[SGRNavbarID];
        if (![ident isKindOfClass:NSString.class] || [tabs containsObject:ident]) continue;
        if (tabs.count >= SGRBarMaxTabs) break;
        [tabs addObject:ident];
    }
    SGRBarState *state = [[SGRBarState alloc] initWithGroups:tabs.count ? @[tabs] : @[]
                                                 capsuleSlot:tabs.count ? 0 : -1
                                                       parts:@[]
                                                      artist:-1
                                                    progress:-1];
    return [[SGRBarLayout alloc] initWithExpanded:state contracted:nil capsule:nil tabLabels:@{} gestures:@{}];
}

NSString *SGRTabKey(NSUInteger index) {
    return [NSString stringWithFormat:@"spotifyglass.tab.%lu", (unsigned long)index];
}

NSDictionary *SGRTabPreferences(NSUInteger index) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:SGRTabKey(index)];
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

void SGRSetTabPreferences(NSUInteger index, NSDictionary *preferences) {
    NSString *key = SGRTabKey(index);
    if (preferences.count) [NSUserDefaults.standardUserDefaults setObject:preferences forKey:key];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
}
