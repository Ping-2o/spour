// The Hub's data: the models, the bundled content that stands in for chroma.pw, the one service seam
// and the saved account. No view, no network.
#import "Shared/Hub/Hub.h"

NSString *const SGHubAccountDrawerFile = @"spotifyglass-account-drawer.plist";
NSString *const SGHubSiteURL = @"https://chroma.pw";
NSString *const SGHubDiscordURL = @"https://discord.gg/chroma";
NSString *const SGHubKoFiURL = @"https://ko-fi.com/chroma";
NSString *const SGHubGitHubURL = @"https://github.com/chroma-pw";

NSString *SGHubKindName(SGHubKind kind) {
    switch (kind) {
        case SGHubKindLook: return @"Look";
        case SGHubKindShader: return @"Shader";
        case SGHubKindLyrics: return @"Lyrics";
        case SGHubKindLockScreen: return @"Lock screen";
        case SGHubKindTabBar: return @"Tab bar";
        case SGHubKindFont: return @"Font";
        case SGHubKindPreset: return @"Preset";
    }
    return @"Look";
}

#pragma mark - items

@implementation SGHubItem

+ (instancetype)itemWithKind:(SGHubKind)kind shared:(NSDictionary *)shared {
    return [self itemWithKind:kind identifier:nil shared:shared];
}

+ (instancetype)itemWithKind:(SGHubKind)kind identifier:(NSString *)identifier shared:(NSDictionary *)shared {
    SGHubItem *item = [SGHubItem new];
    item.kind = kind;
    item.shared = shared ?: @{};
    item.serverID = identifier;
    item.key = identifier.length ? [NSString stringWithFormat:@"%ld:%@", (long)kind, identifier]
                                 : [NSString stringWithFormat:@"%ld:%@", (long)kind, item.shared[@"name"] ?: @"item"];
    return item;
}

- (NSString *)name { return self.shared[@"name"] ?: @"Untitled"; }
- (NSString *)author { return self.shared[@"author"] ?: @"Someone"; }
- (NSString *)handle { return self.shared[@"handle"] ?: [self.author lowercaseString]; }
- (NSString *)libraryID { return self.shared[@"libraryID"] ?: self.serverID; }
- (NSInteger)hearts { return [self.shared[@"hearts"] integerValue]; }
- (NSInteger)phones { return [self.shared[@"phones"] integerValue]; }
- (NSInteger)week { return [self.shared[@"week"] integerValue]; }
- (NSInteger)before { return [self.shared[@"before"] integerValue]; }
- (NSInteger)recent { return [self.shared[@"recent"] integerValue]; }

- (NSDate *)published {
    NSString *text = self.shared[@"published"];
    if (![text isKindOfClass:NSString.class]) return nil;
    static NSISO8601DateFormatter *formatter;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ formatter = [NSISO8601DateFormatter new]; });
    return [formatter dateFromString:text];
}

@end

#pragma mark - shelves and sections

@implementation SGHubShelf
@end

@implementation SGHubSection
@end

@implementation SGHubMakerRow
@end

@implementation SGHubSearchRow
@end

@implementation SGHubPerson
@end

@implementation SGHubSetupTile
@end

@implementation SGNewsItem
@end

@implementation SGHubHome
- (BOOL)isEmpty { return self.hero.count == 0 && self.rows.count == 0 && self.people.count == 0; }
@end

#pragma mark - the service seam

static SGHubServiceHandler sgService;

SGHubServiceHandler SGHubServiceHandlerHook(void) {
    return sgService;
}

void SGHubServiceHandlerSet(SGHubServiceHandler handler) {
    sgService = [handler copy];
}

id SGHubFetch(NSString *path, NSDictionary *query) {
    // No backend by default: the hook is the only way out, and it is nil here.
    SGHubServiceHandler handler = SGHubServiceHandlerHook();
    if (handler) {
        id answer = handler(path, query);
        if (answer) return answer;
    }
    if ([path isEqualToString:@"home"]) return SGHubLocalHome();
    if ([path isEqualToString:@"news"]) return SGHubLocalNews();
    if ([path isEqualToString:@"people"]) return SGHubLocalPeople();
    if ([path isEqualToString:@"looks"]) return SGHubLocalItems();
    if ([path isEqualToString:@"makers"]) return SGHubLocalMakers(query[@"order"] ?: @"hearts");
    if ([path isEqualToString:@"releases"]) return SGHubReleaseNotes();
    return @[];
}

#pragma mark - bundled content

static NSDictionary *sgItem(NSString *name, NSString *author, NSString *handle, NSInteger hearts,
                            NSInteger phones, NSInteger week, NSInteger before, NSString *published) {
    return @{ @"name": name, @"author": author, @"handle": handle,
              @"hearts": @(hearts), @"phones": @(phones), @"week": @(week), @"before": @(before),
              @"recent": @(week / 2), @"published": published };
}

NSArray<SGHubItem *> *SGHubLocalItems(void) {
    static NSArray<SGHubItem *> *items;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        items = @[
            [SGHubItem itemWithKind:SGHubKindLook identifier:@"local.aurora"
                            shared:sgItem(@"Aurora", @"Mira", @"mira", 412, 1203, 86, 71, @"2026-11-28T10:00:00Z")],
            [SGHubItem itemWithKind:SGHubKindShader identifier:@"local.tide"
                             shared:sgItem(@"Tide", @"Kai", @"kai", 298, 844, 54, 60, @"2026-12-02T09:30:00Z")],
            [SGHubItem itemWithKind:SGHubKindLyrics identifier:@"local.verse"
                             shared:sgItem(@"Verse", @"Noor", @"noor", 187, 512, 33, 25, @"2026-12-05T18:20:00Z")],
            [SGHubItem itemWithKind:SGHubKindLockScreen identifier:@"local.night"
                             shared:sgItem(@"Night", @"Ivo", @"ivo", 164, 466, 29, 31, @"2026-11-20T12:00:00Z")],
            [SGHubItem itemWithKind:SGHubKindTabBar identifier:@"local.rail"
                             shared:sgItem(@"Rail", @"Sena", @"sena", 121, 390, 24, 19, @"2026-12-08T08:10:00Z")],
            [SGHubItem itemWithKind:SGHubKindFont identifier:@"local.grotesk"
                             shared:sgItem(@"Grotesk", @"Paz", @"paz", 98, 275, 18, 14, @"2026-11-30T15:45:00Z")],
            [SGHubItem itemWithKind:SGHubKindPreset identifier:@"local.dusk"
                             shared:sgItem(@"Dusk", @"Rami", @"rami", 76, 231, 15, 12, @"2026-12-10T21:05:00Z")],
        ];
    });
    return items;
}

NSArray<SGHubPerson *> *SGHubLocalPeople(void) {
    static NSArray<SGHubPerson *> *people;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray<SGHubPerson *> *list = [NSMutableArray array];
        for (NSDictionary *row in @[ @{ @"handle": @"mira", @"name": @"Mira", @"items": @12, @"hearts": @412 },
                                     @{ @"handle": @"kai", @"name": @"Kai", @"items": @9, @"hearts": @298 },
                                     @{ @"handle": @"noor", @"name": @"Noor", @"items": @7, @"hearts": @187 },
                                     @{ @"handle": @"ivo", @"name": @"Ivo", @"items": @5, @"hearts": @164 } ]) {
            SGHubPerson *person = [SGHubPerson new];
            person.handle = row[@"handle"];
            person.name = row[@"name"];
            person.items = [row[@"items"] integerValue];
            person.hearts = [row[@"hearts"] integerValue];
            person.phones = person.hearts * 3;
            person.joined = [NSDate dateWithTimeIntervalSince1970:1735689600];
            [list addObject:person];
        }
        people = list;
    });
    return people;
}

NSArray<SGNewsItem *> *SGHubLocalNews(void) {
    static NSArray<SGNewsItem *> *news;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        SGNewsItem *a = [SGNewsItem new];
        a.identifier = @"local.welcome";
        a.kind = @"note";
        a.severity = @"normal";
        a.headline = @"Welcome to the Hub";
        a.message = @"Looks, shaders and people who share them. Everything here stays on this iPhone "
                    @"while spour has no service of its own.";
        a.eventAt = [NSDate dateWithTimeIntervalSince1970:1765000000];

        SGNewsItem *b = [SGNewsItem new];
        b.identifier = @"local.discord";
        b.kind = @"community";
        b.severity = @"normal";
        b.headline = @"Chroma on Discord";
        b.message = @"The community's own room, for help and for what people make.";
        b.buttonLabel = @"Join the Discord";
        b.buttonTarget = SGHubDiscordURL;
        b.eventAt = [NSDate dateWithTimeIntervalSince1970:1764500000];

        news = @[ a, b ];
    });
    return news;
}

SGHubHome *SGHubLocalHome(void) {
    static SGHubHome *home;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray<SGHubItem *> *items = SGHubLocalItems();
        home = [SGHubHome new];
        home.hero = [items subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)3, items.count))];
        home.heroDays = 7;
        home.trending = items;
        home.most = [items sortedArrayUsingComparator:^NSComparisonResult(SGHubItem *a, SGHubItem *b) {
            return [@(b.phones) compare:@(a.phones)];
        }];
        home.rising = [items filteredArrayUsingPredicate:
                       [NSPredicate predicateWithBlock:^BOOL(SGHubItem *item, NSDictionary *bindings) {
            return item.week > item.before;
        }]];
        home.fresh = [items filteredArrayUsingPredicate:
                      [NSPredicate predicateWithBlock:^BOOL(SGHubItem *item, NSDictionary *bindings) {
            return item.published && -[item.published timeIntervalSinceNow] < 14 * 86400;
        }]];
        home.freshCount = home.fresh.count;
        home.freshDays = 14;
        NSMutableDictionary<NSString *, SGHubShelf *> *rows = [NSMutableDictionary dictionary];
        for (SGHubKind kind = SGHubKindLook; kind <= SGHubKindPreset; kind++) {
            NSArray<SGHubItem *> *ofKind = [items filteredArrayUsingPredicate:
                                           [NSPredicate predicateWithBlock:^BOOL(SGHubItem *item, NSDictionary *bindings) {
                return item.kind == kind;
            }]];
            if (ofKind.count == 0) continue;
            SGHubShelf *shelf = [SGHubShelf new];
            shelf.kind = kind;
            shelf.list = [SGHubKindName(kind) lowercaseString];
            shelf.title = SGHubKindName(kind);
            shelf.items = ofKind;
            shelf.fetched = [NSDate date];
            rows[shelf.list] = shelf;
        }
        home.rows = rows;
        home.counts = @{ @"looks": @(items.count), @"people": @(SGHubLocalPeople().count) };
        home.people = SGHubLocalPeople();
    });
    return home;
}

NSArray<SGHubItem *> *SGHubLocalMakers(NSString *order) {
    NSArray<SGHubItem *> *items = SGHubLocalItems();
    if ([order isEqualToString:@"new"]) {
        return [items sortedArrayUsingComparator:^NSComparisonResult(SGHubItem *a, SGHubItem *b) {
            return [b.published ?: NSDate.distantPast compare:a.published ?: NSDate.distantPast];
        }];
    }
    return [items sortedArrayUsingComparator:^NSComparisonResult(SGHubItem *a, SGHubItem *b) {
        return [@(b.hearts) compare:@(a.hearts)];
    }];
}

NSArray<NSString *> *SGHubReleaseNotes(void) {
    return @[ (@"The Hub: looks, shaders, lyric styles, lock screen styles, tab bars, fonts and presets, "
               @"each shown on an iPhone before you get it."),
              @"News, the latest release and the people who make things, in one place.",
              @"Sections keep the list short: what is trending, what is most downloaded and what rose this week." ];
}

#pragma mark - the saved account

NSDictionary *SGHubSavedProfile(void) {
    id saved = [NSUserDefaults.standardUserDefaults objectForKey:SGHubKeyAccountProfile];
    return [saved isKindOfClass:NSDictionary.class] ? saved : nil;
}

void SGHubSaveProfile(NSDictionary *profile) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    if (profile.count) [defaults setObject:profile forKey:SGHubKeyAccountProfile];
    else [defaults removeObjectForKey:SGHubKeyAccountProfile];
}

NSArray<NSDictionary *> *SGHubSavedFaces(void) {
    id faces = [NSUserDefaults.standardUserDefaults objectForKey:@"spotifyglass.account.faces"];
    return [faces isKindOfClass:NSArray.class] ? faces : @[];
}

void SGHubSaveFaces(NSArray<NSDictionary *> *faces) {
    [NSUserDefaults.standardUserDefaults setObject:faces ?: @[] forKey:@"spotifyglass.account.faces"];
}

NSString *SGHubAccountDrawerPath(void) {
    NSString *library = NSSearchPathForDirectoriesInDomains(NSLibraryDirectory, NSUserDomainMask, YES).firstObject;
    return [library stringByAppendingPathComponent:SGHubAccountDrawerFile];
}
