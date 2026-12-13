// The lock screen style model and the library of styles on this phone. See SGLockStyle.h.
#import "Core/SGCore.h"
#import "SGLSEngine.h"
#import "SGLSFonts.h"
#import "SGLockStyle.h"

NSString *const SGLockStyleGroupArtwork = @"com.spotifyglass.lockartwork";
NSString *const SGLockStyleGroupCover = @"com.spotifyglass.lockcover";
NSString *const SGLockStyleGroupLyrics = @"com.spotifyglass.locklyrics";
NSString *const SGLockStyleGroupPreview = @"com.spotifyglass.lockpreview";
NSString *const SGLockStyleGroupEngine = @"com.spotifyglass.lockstyle.engine";

NSNotificationName const SGLockStyleLibraryDidChange = @"SGLockStyleLibraryDidChange";
NSNotificationName const SGLockStyleFontsDidProgress = @"SGLockStyleFontsDidProgress";

// The group the app and the widget share. extension/AppGroups maps Spotify's own group.* suites onto
// the signer's real group; this is the one it names first, so a re-signed build finds the same folder
// in both processes. Without any group (a plain tweak build) the app's own Library stands in.
static NSString *const kSharedGroup = @"group.com.spotify.client.widget";

NSURL *SGLockStyleContainer(void) {
    static NSURL *url;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSFileManager *files = NSFileManager.defaultManager;
        NSURL *group = [files containerURLForSecurityApplicationGroupIdentifier:kSharedGroup];
        if (!group) group = [files URLsForDirectory:NSLibraryDirectory inDomains:NSUserDomainMask].firstObject;
        url = [group URLByAppendingPathComponent:@"LockScreen" isDirectory:YES];
        [files createDirectoryAtURL:url withIntermediateDirectories:YES attributes:nil error:NULL];
    });
    return url;
}

NSUserDefaults *SGLockStyleDefaults(NSString *suite) {
    return [[NSUserDefaults alloc] initWithSuiteName:suite] ?: NSUserDefaults.standardUserDefaults;
}

static NSString *stringOf(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static NSArray<NSString *> *stringsOf(id value) {
    if (![value isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (id item in (NSArray *)value) if ([item isKindOfClass:NSString.class]) [out addObject:item];
    return out;
}

#pragma mark - SGLockStyle

@implementation SGLockStyle

- (NSInteger)kind {
    return [self.styleId hasPrefix:@"builtin:"] ? 0 : 1;
}

- (NSDictionary *)JSON {
    NSMutableDictionary *json = [NSMutableDictionary dictionary];
    json[@"id"] = self.styleId ?: @"";
    json[@"name"] = self.name ?: @"";
    json[@"author"] = self.author ?: @"";
    json[@"css"] = self.css ?: @"";
    json[@"html"] = self.htmlTemplate ?: @"";
    json[@"fonts"] = self.fonts ?: @[];
    json[@"versionId"] = self.versionId ?: @"";
    json[@"version"] = @(self.version);
    if (self.extra.count) json[@"extra"] = self.extra;
    return json;
}

+ (instancetype)styleWithJSON:(NSDictionary *)JSON {
    if (![JSON isKindOfClass:NSDictionary.class]) return nil;
    SGLockStyle *style = [SGLockStyle new];
    style.styleId = stringOf(JSON[@"id"]) ?: stringOf(JSON[@"styleId"]);
    if (!style.styleId.length) return nil;
    style.name = stringOf(JSON[@"name"]) ?: style.styleId;
    style.author = stringOf(JSON[@"author"]);
    style.css = stringOf(JSON[@"css"]);
    style.htmlTemplate = stringOf(JSON[@"html"]) ?: stringOf(JSON[@"htmlTemplate"]);
    style.fonts = stringsOf(JSON[@"fonts"]);
    style.versionId = stringOf(JSON[@"versionId"]);
    style.version = [JSON[@"version"] respondsToSelector:@selector(integerValue)] ? [JSON[@"version"] integerValue] : 0;
    NSMutableDictionary *extra = [NSMutableDictionary dictionary];
    for (NSString *key in JSON) {
        if ([key isEqual:@"id"] || [key isEqual:@"styleId"] || [key isEqual:@"name"] || [key isEqual:@"author"] ||
            [key isEqual:@"css"] || [key isEqual:@"html"] || [key isEqual:@"htmlTemplate"] || [key isEqual:@"fonts"] ||
            [key isEqual:@"versionId"] || [key isEqual:@"version"]) continue;
        extra[key] = JSON[key];
    }
    style.extra = extra.count ? extra : nil;
    return style;
}

@end

#pragma mark - SGLockStyleCard

@implementation SGLockStyleCard

- (NSDictionary *)JSON {
    static NSDateFormatter *clock, *day;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        clock = [NSDateFormatter new];
        clock.dateFormat = @"h:mm a";
        day = [NSDateFormatter new];
        day.dateFormat = @"EEEE, MMMM d";
    });
    NSDate *now = self.now ?: [NSDate date];
    NSDateComponents *parts = [NSCalendar.currentCalendar components:(NSCalendarUnitHour | NSCalendarUnitMinute | NSCalendarUnitWeekday | NSCalendarUnitDay | NSCalendarUnitMonth | NSCalendarUnitYear) fromDate:now];
    NSString *period = parts.hour < 12 ? @"AM" : @"PM";
    NSInteger hour = parts.hour % 12; if (hour == 0) hour = 12;
    NSMutableDictionary *json = [NSMutableDictionary dictionary];
    json[@"kind"] = self.kind ?: @"line";
    json[@"line"] = self.line ?: @"";
    json[@"prev"] = self.prev ?: @"";
    json[@"next"] = self.next ?: @"";
    json[@"translation"] = self.translation ?: @"";
    json[@"time"] = self.time ?: @"";
    json[@"prevTime"] = self.prevTime ?: @"";
    json[@"nextTime"] = self.nextTime ?: @"";
    json[@"title"] = self.title ?: @"";
    json[@"artist"] = self.artist ?: @"";
    json[@"album"] = self.album ?: @"";
    json[@"lang"] = self.lang ?: @"en";
    json[@"dir"] = self.rtl ? @"rtl" : @"ltr";
    json[@"index"] = @(self.index);
    json[@"count"] = @(self.count);
    json[@"progress"] = @(self.progress);
    NSMutableArray *palette = [NSMutableArray array];
    NSMutableDictionary *colors = [NSMutableDictionary dictionary];
    NSArray<NSString *> *names = @[@"accent", @"c1", @"c2", @"c3", @"c4"];
    for (NSUInteger at = 0; at < self.palette.count && at < names.count; at++) {
        UIColor *color = self.palette[at];
        CGFloat r = 0, g = 0, b = 0, a = 1;
        [color getRed:&r green:&g blue:&b alpha:&a];
        NSString *hex = [NSString stringWithFormat:@"#%02x%02x%02x", (int)round(r * 255), (int)round(g * 255), (int)round(b * 255)];
        colors[names[at]] = hex;
        [palette addObject:hex];
    }
    json[@"palette"] = colors;
    json[@"now"] = @{
        @"clock": [clock stringFromDate:now], @"hour": @(hour).stringValue, @"minute": [NSString stringWithFormat:@"%02ld", (long)parts.minute],
        @"period": period, @"date": [day stringFromDate:now], @"weekday": @(parts.weekday).stringValue,
        @"day": @(parts.day).stringValue, @"month": @(parts.month).stringValue, @"year": @(parts.year).stringValue,
        @"hours": @(parts.hour), @"minutes": @(parts.minute),
    };
    return json;
}

+ (instancetype)sampleOfKind:(NSString *)kind {
    SGLockStyleCard *card = [SGLockStyleCard new];
    card.kind = kind ?: @"line";
    card.line = @"We ran before the doors could close";
    card.prev = @"The platform lights were humming low";
    card.next = @"And laughed the whole way through the tunnel";
    card.translation = @"Běželi jsme, než se zavřely dveře";
    card.time = @"1:42";
    card.prevTime = @"1:38";
    card.nextTime = @"1:47";
    card.index = 12;
    card.count = 38;
    card.progress = 0.38;
    card.title = @"Last Train Home";
    card.artist = @"The Demo Band";
    card.album = @"Night Lines";
    card.lang = @"en";
    card.now = [NSDate date];
    card.palette = @[[UIColor colorWithRed:0.95 green:0.60 blue:0.35 alpha:1],
                     [UIColor colorWithRed:0.95 green:0.60 blue:0.35 alpha:1],
                     [UIColor colorWithRed:0.78 green:0.34 blue:0.42 alpha:1],
                     [UIColor colorWithRed:0.05 green:0.08 blue:0.20 alpha:1],
                     [UIColor colorWithRed:1.00 green:0.89 blue:0.66 alpha:1]];
    if ([card.kind isEqual:@"intro"]) { card.line = @"♪"; card.prev = nil; card.translation = nil; card.time = @"0:00"; card.index = 0; card.progress = 0; card.next = card.prev; card.nextTime = @"0:12"; }
    if ([card.kind isEqual:@"gap"]) { card.line = @"♪"; card.translation = nil; card.time = @"2:31"; card.progress = 0.62; }
    if ([card.kind isEqual:@"outro"]) { card.line = @"♪"; card.next = nil; card.translation = nil; card.time = @"3:58"; card.index = 38; card.progress = 1; }
    return card;
}

+ (instancetype)sample {
    return [self sampleOfKind:@"line"];
}

@end

#pragma mark - SGLockPreviewCard

@implementation SGLockPreviewCard
@end

#pragma mark - SGLockStyleRefresh

@implementation SGLockStyleRefresh

- (NSString *)summary {
    if (self.error) return self.error.localizedDescription;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (self.added) [parts addObject:[NSString stringWithFormat:@"%lu new", (unsigned long)self.added]];
    if (self.updated) [parts addObject:[NSString stringWithFormat:@"%lu updated", (unsigned long)self.updated]];
    if (self.removed) [parts addObject:[NSString stringWithFormat:@"%lu removed", (unsigned long)self.removed]];
    if (self.downloadsUpdated) [parts addObject:[NSString stringWithFormat:@"%lu downloads", (unsigned long)self.downloadsUpdated]];
    if (self.takenDown) [parts addObject:[NSString stringWithFormat:@"%lu taken down", (unsigned long)self.takenDown]];
    return parts.count ? [parts componentsJoinedByString:@", "] : @"Nothing changed";
}

@end

#pragma mark - SGLockStyleThumbAsk

@implementation SGLockStyleThumbAsk

- (instancetype)init {
    if ((self = [super init])) _waiters = [NSMutableArray array];
    return self;
}

@end

#pragma mark - Library

static NSArray<SGLockStyle *> *Builtins(void) {
    NSMutableArray<SGLockStyle *> *styles = [NSMutableArray array];

    SGLockStyle *classic = [SGLockStyle new];
    classic.styleId = @"builtin:classic";
    classic.name = @"Classic";
    classic.author = @"spoti.pw";
    classic.version = 1;
    classic.fonts = @[@"system"];
    classic.css = @"card { color: #fff; background: linear-gradient(160deg, accent, c3); }\nline { font-size: 17; font-weight: 600; }\nartist { font-size: 12; opacity: .8; }";
    classic.htmlTemplate = @"<card><artist>{{artist}}</artist><line>{{line}}</line><time>{{time}}</time></card>";

    SGLockStyle *vinyl = [SGLockStyle new];
    vinyl.styleId = @"builtin:vinyl";
    vinyl.name = @"Vinyl";
    vinyl.author = @"spoti.pw";
    vinyl.version = 1;
    vinyl.fonts = @[@"rounded"];
    vinyl.css = @"card { color: #f7f2e8; background: radial-gradient(circle at 30% 20%, c2, c3); }\nline { font-size: 16; font-weight: 700; }";
    vinyl.htmlTemplate = @"<card><line>{{line}}</line><artist>{{artist}} · {{album}}</artist></card>";

    SGLockStyle *messages = [SGLockStyle new];
    messages.styleId = @"builtin:messages";
    messages.name = @"Messages";
    messages.author = @"spoti.pw";
    messages.version = 1;
    messages.fonts = @[@"serif"];
    messages.css = @"card { color: #111; background: rgba(255,255,255,.86); border-radius: 18; }\nline { font-size: 16; }\nprev { opacity: .5; }";
    messages.htmlTemplate = @"<card><prev>{{prev}}</prev><line>{{line}}</line><next>{{next}}</next></card>";

    [styles addObject:classic];
    [styles addObject:vinyl];
    [styles addObject:messages];
    return styles;
}

NSArray<SGLockStyle *> *SGLockStyleBuiltins(void) {
    return Builtins();
}

static NSURL *StyleFolder(void) {
    NSURL *folder = [SGLockStyleContainer() URLByAppendingPathComponent:@"Styles" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    return folder;
}

static NSURL *StyleFile(NSString *styleId) {
    NSString *safe = [[styleId componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/:"]] componentsJoinedByString:@"-"];
    return [StyleFolder() URLByAppendingPathComponent:[safe stringByAppendingPathExtension:@"json"]];
}

NSArray<SGLockStyle *> *SGLockStyleLibrary(void) {
    NSMutableArray<SGLockStyle *> *styles = [Builtins() mutableCopy];
    NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:StyleFolder() includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:NULL];
    for (NSURL *file in [files sortedArrayUsingSelector:@selector(path)]) {
        if (![file.pathExtension isEqualToString:@"json"]) continue;
        NSData *data = [NSData dataWithContentsOfURL:file];
        NSDictionary *json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        SGLockStyle *style = [SGLockStyle styleWithJSON:json];
        if (style) [styles addObject:style];
    }
    return styles;
}

SGLockStyle *SGLockStyleWithID(NSString *styleId) {
    if (!styleId.length) return nil;
    for (SGLockStyle *style in SGLockStyleLibrary()) if ([style.styleId isEqualToString:styleId]) return style;
    return nil;
}

void SGLockStyleStoreSave(SGLockStyle *style) {
    if (!style.styleId.length) return;
    NSData *data = [NSJSONSerialization dataWithJSONObject:style.JSON options:NSJSONWritingPrettyPrinted error:NULL];
    if (data) [data writeToURL:StyleFile(style.styleId) atomically:YES];
    [NSNotificationCenter.defaultCenter postNotificationName:SGLockStyleLibraryDidChange object:style];
}

BOOL SGLockStyleRemove(NSString *styleId) {
    if (!styleId.length || [styleId hasPrefix:@"builtin:"]) return NO;
    BOOL gone = [NSFileManager.defaultManager removeItemAtURL:StyleFile(styleId) error:NULL];
    if (gone) [NSNotificationCenter.defaultCenter postNotificationName:SGLockStyleLibraryDidChange object:styleId];
    return gone;
}

SGLockStyle *SGLockStyleCurrent(void) {
    return SGLockStyleWithID([NSUserDefaults.standardUserDefaults stringForKey:SGKeyLockStyle]) ?: Builtins().firstObject;
}

static NSMutableDictionary<NSString *, UIImage *> *Thumbs(void) {
    static NSMutableDictionary *thumbs;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ thumbs = [NSMutableDictionary dictionary]; });
    return thumbs;
}

UIImage *SGLockStyleThumbnail(SGLockStyle *style, CGSize size, UIImage *cover) {
    if (!style) return nil;
    (void)cover;   // the engine draws the style from its palette; a cover is for the artwork preview
    NSString *key = [NSString stringWithFormat:@"%@|%.0fx%.0f", style.styleId, size.width, size.height];
    UIImage *cached = Thumbs()[key];
    if (cached) return cached;
    // The engine is in Shared/LockScreen/SGLSEngine; the library keeps one running per engine source
    // and the cache of what it drew, so a list of styles pays for the JavaScript context once.
    static SGLSEngine *engine;
    static NSString *engineSource;
    NSString *source = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyLockStyleEngine];
    if (!engine || !(engineSource == source || [engineSource isEqualToString:source])) {
        engine = nil;
        engineSource = source;
        engine = [[SGLSEngine alloc] initWithSource:source fonts:[[SGLSFonts alloc] initWithResolver:nil]];
    }
    NSString *problem = nil;
    UIImage *image = [engine renderCSS:style.css template:style.htmlTemplate data:[SGLockStyleCard sample].JSON width:size.width height:size.height problem:&problem];
    if (!image && problem) SGLog(@"lock style: %@: %@", style.styleId, problem);
    if (image) Thumbs()[key] = image;
    return image;
}
