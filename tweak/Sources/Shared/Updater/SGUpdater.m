#import <UIKit/UIKit.h>
#import <mach-o/dyld.h>
#import <string.h>
#import <sys/utsname.h>
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "SGUpdater.h"

NSString *const SGUpdateEndpointReleases = @"https://chroma.pw/api/update";
NSString *const SGUpdateEndpointCrash = @"https://chroma.pw/api/crash";
NSString *const SGUpdateEndpointCertificate = @"https://chroma.pw/api/certificate?services=2";
NSString *const SGUpdateEndpointCertificateShort = @"https://chroma.pw/go/cert";
NSString *const SGUpdateEndpointFlare = @"https://chroma.pw/go/flare";
NSString *const SGUpdateReleasesPage = @"https://github.com/Ping-2o/spour/releases";
NSString *const SGSupportedSpotifyVersion = @"9.1.78";

NSString *const SGKeyUpdateChecked = @"spotifyglass.update.checked";
NSString *const SGKeyUpdateNotice = @"spotifyglass.update.notice";
NSString *const SGKeyUpdateReleases = @"spotifyglass.update.releases";
NSString *const SGKeyUpdateTold = @"spotifyglass.update.told";
NSString *const SGKeySpotifyVersionWarned = @"spotifyglass.spotifyversion.warned";
NSString *const SGKeyEeveeWarned = @"spotifyglass.eevee.warned";
NSString *const SGKeyLiveContainerWarned = @"spotifyglass.livecontainer.warned";
NSString *const SGKeyDuoCompatibility = @"spotifyglass.duo.compatibility";
NSString *const SGKeyDuoPromptSeen = @"spotifyglass.duo.promptSeen";

NSErrorDomain const SGUpdateServiceErrorDomain = @"spotifyglass.update.service";

static NSString *stringOr(id value, NSString *fallback) {
    return [value isKindOfClass:NSString.class] ? value : fallback;
}

#pragma mark - models

@implementation SGUpdateChange
@end

@implementation SGUpdateRow
@end

@implementation SGUpdateGroup
@end

@implementation SGUpdateRelease

+ (instancetype)releaseWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    SGUpdateRelease *release = [SGUpdateRelease new];
    release.version = stringOr(dictionary[@"version"], @"");
    release.date = stringOr(dictionary[@"date"], @"");
    release.url = stringOr(dictionary[@"url"], @"");
    NSMutableArray<SGUpdateChange *> *changes = [NSMutableArray array];
    id list = dictionary[@"changes"];
    if ([list isKindOfClass:NSArray.class]) {
        for (id item in list) {
            SGUpdateChange *change = [SGUpdateChange new];
            if ([item isKindOfClass:NSDictionary.class]) {
                change.kind = stringOr(item[@"kind"], @"");
                change.text = stringOr(item[@"text"], @"");
                change.url = stringOr(item[@"url"], nil);
            } else {
                change.text = stringOr(item, @"");
            }
            if (change.text.length) [changes addObject:change];
        }
    }
    release.changes = changes;
    return release.version.length ? release : nil;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableArray *changes = [NSMutableArray array];
    for (SGUpdateChange *change in self.changes) {
        NSMutableDictionary *item = [@{@"kind": change.kind ?: @"", @"text": change.text ?: @""} mutableCopy];
        if (change.url.length) item[@"url"] = change.url;
        [changes addObject:item];
    }
    return @{@"version": self.version ?: @"", @"date": self.date ?: @"", @"url": self.url ?: @"", @"changes": changes};
}

@end

@implementation SGWhatsNewEntry
@end

#pragma mark - the service

// The handler when none is installed: every ask is answered as unavailable, and it opens no socket.
@interface SGNoUpdateService : NSObject <SGUpdateService>
@end

@implementation SGNoUpdateService
- (void)fetchReleases:(void (^)(NSArray<SGUpdateRelease *> *, NSError *))reply {
    if (reply) reply(nil, SGUpdateServiceUnavailableError());
}
- (void)fetchCertificateForServices:(void (^)(NSDictionary *, NSError *))reply {
    if (reply) reply(nil, SGUpdateServiceUnavailableError());
}
- (void)sendReport:(NSDictionary *)report reply:(void (^)(NSDictionary *, NSError *))reply {
    if (reply) reply(nil, SGUpdateServiceUnavailableError());
}
- (void)uploadRecordingAtURL:(NSURL *)url reply:(void (^)(NSString *, NSError *))reply {
    if (reply) reply(nil, SGUpdateServiceUnavailableError());
}
- (void)fetchSentReports:(void (^)(NSArray<NSDictionary *> *, NSError *))reply {
    if (reply) reply(nil, SGUpdateServiceUnavailableError());
}
@end

static id<SGUpdateService> sgService;
static SGNoUpdateService *sgNoService;

id<SGUpdateService> SGUpdateServiceHandler(void) {
    if (sgService) return sgService;
    if (!sgNoService) sgNoService = [SGNoUpdateService new];
    return sgNoService;
}

void SGSetUpdateServiceHandler(id<SGUpdateService> handler) {
    sgService = handler;
}

NSError *SGUpdateServiceUnavailableError(void) {
    return [NSError errorWithDomain:SGUpdateServiceErrorDomain code:SGUpdateServiceUnavailable
                           userInfo:@{NSLocalizedDescriptionKey: @"The update service isn't set up in this build."}];
}

#pragma mark - the updater

@implementation SGUpdater

+ (instancetype)shared {
    static SGUpdater *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGUpdater new]; });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _currentVersion = @(SG_VERSION);
    NSArray *stored = [NSUserDefaults.standardUserDefaults arrayForKey:SGKeyUpdateReleases];
    NSMutableArray<SGUpdateRelease *> *releases = [NSMutableArray array];
    for (id item in stored) {
        SGUpdateRelease *release = [SGUpdateRelease releaseWithDictionary:item];
        if (release) [releases addObject:release];
    }
    _releases = releases;
    return self;
}

// "0.14.1" against "0.15": the numbers position by position, a missing one counting zero.
+ (BOOL)version:(NSString *)candidate isNewerThan:(NSString *)current {
    NSArray<NSString *> *left = [candidate componentsSeparatedByString:@"."];
    NSArray<NSString *> *right = [current componentsSeparatedByString:@"."];
    for (NSUInteger i = 0; i < MAX(left.count, right.count); i++) {
        NSInteger a = i < left.count ? left[i].integerValue : 0;
        NSInteger b = i < right.count ? right[i].integerValue : 0;
        if (a != b) return a > b;
    }
    return NO;
}

- (SGUpdateRelease *)newestRelease {
    SGUpdateRelease *newest = nil;
    for (SGUpdateRelease *release in self.releases) {
        if (!newest || [SGUpdater version:release.version isNewerThan:newest.version]) newest = release;
    }
    return newest;
}

- (BOOL)updateAvailable {
    SGUpdateRelease *newest = self.newestRelease;
    return newest && [SGUpdater version:newest.version isNewerThan:self.currentVersion];
}

- (void)refreshWithReply:(void (^)(NSArray<SGUpdateRelease *> *, NSError *))reply {
    id<SGUpdateService> service = SGUpdateServiceHandler();
    if (![service respondsToSelector:@selector(fetchReleases:)]) {
        if (reply) reply(nil, SGUpdateServiceUnavailableError());
        return;
    }
    [service fetchReleases:^(NSArray<SGUpdateRelease *> *releases, NSError *error) {
        if (releases) {
            self.releases = releases;
            NSMutableArray *stored = [NSMutableArray array];
            for (SGUpdateRelease *release in releases) [stored addObject:release.dictionaryRepresentation];
            NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
            [store setObject:stored forKey:SGKeyUpdateReleases];
            [store setObject:@([NSDate.date timeIntervalSince1970]) forKey:SGKeyUpdateChecked];
            [store setObject:error.localizedDescription ?: @"ok" forKey:SGKeyUpdateNotice];
        }
        [NSNotificationCenter.defaultCenter postNotificationName:SGUpdateCheckedNotification object:nil];
        if (reply) reply(releases, error);
    }];
}

- (void)noteSeen {
    NSString *version = self.newestRelease.version;
    if (version.length) [NSUserDefaults.standardUserDefaults setObject:version forKey:SGKeyUpdateTold];
}

@end

#pragma mark - incompatibility

@implementation SGIncompatibility

static NSString *deviceModel(void) {
    struct utsname info;
    return uname(&info) == 0 ? @(info.machine) : @"iPhone";
}

static BOOL runningInLiveContainer(void) {
    return [NSBundle.mainBundle.bundlePath containsString:@"LiveContainer"];
}

static BOOL runningWithEevee(void) {
    for (NSString *name in @[@"EeveeSpotify", @"EeveeSpotifyReborn", @"EeveeCore"]) {
        if (NSClassFromString(name)) return YES;
    }
    uint32_t count = _dyld_image_count();
    for (uint32_t i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        if (name && strstr(name, "Eevee")) return YES;
    }
    return NO;
}

+ (instancetype)itemWithTitle:(NSString *)title subtitle:(NSString *)subtitle message:(NSString *)message key:(NSString *)key {
    SGIncompatibility *item = [SGIncompatibility new];
    item.title = title;
    item.subtitle = subtitle;
    item.message = message;
    item.key = key;
    item.stamp = [NSString stringWithFormat:@"%@ · iOS %@", deviceModel(), UIDevice.currentDevice.systemVersion];
    return item;
}

+ (NSArray<SGIncompatibility *> *)all {
    NSMutableArray<SGIncompatibility *> *items = [NSMutableArray array];
    NSString *spotify = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    if (spotify.length && ![spotify isEqualToString:SGSupportedSpotifyVersion]) {
        [items addObject:[self itemWithTitle:[NSString stringWithFormat:@"Spotify %@ isn't supported", spotify]
                                   subtitle:[NSString stringWithFormat:@"The mod is made for %@ only", SGSupportedSpotifyVersion]
                                    message:[NSString stringWithFormat:@"Spour is made for Spotify %@ only. On any other version parts of it break or go missing, so it won't work the way you expect.\n\nPlease don't open issues or report bugs on Discord from this setup. Use a %@ IPA instead.", SGSupportedSpotifyVersion, SGSupportedSpotifyVersion]
                                        key:SGKeySpotifyVersionWarned]];
    }
    if (runningWithEevee()) {
        [items addObject:[self itemWithTitle:@"EeveeSpotify isn't supported"
                                   subtitle:@"It is injected alongside Spour"
                                    message:@"Spour isn't made to run alongside EeveeSpotify. Both change the same parts of Spotify, so things break or behave in ways you don't expect.\n\nPlease don't open issues or report bugs on Discord from this setup. Use an IPA without EeveeSpotify instead."
                                        key:SGKeyEeveeWarned]];
    }
    if (runningInLiveContainer()) {
        [items addObject:[self itemWithTitle:@"Running inside LiveContainer"
                                   subtitle:@"Sing and the Live Activity don't work there"
                                    message:@"Some of Spour's features, such as Sing and the Live Activity, don't work when Spotify runs inside LiveContainer.\n\nPlease don't open issues or report bugs on Discord from this setup. Install the IPA normally instead."
                                        key:SGKeyLiveContainerWarned]];
    }
    return items;
}

@end
