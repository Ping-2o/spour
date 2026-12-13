#import "Core/SGCore.h"
#import "SGRArtworkKit.h"
#import "SGRLookKit.h"
#import "SGRTokens.h"

NSNotificationName const SGRLooksChangedNotification = @"spotifyglass.looks.changed";

BOOL SGRLookCustomEnabled(void) { return SGFlag(SGRKeyLookCustom, NO); }
BOOL SGRLookOwnSharesEnabled(void) { return SGFlag(SGRKeyLookOwnShares, NO); }

#pragma mark - helpers

static NSString *SGRLString(id value) { return [value isKindOfClass:NSString.class] ? value : nil; }
static NSInteger SGRLInteger(id value) { return [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0; }
static BOOL SGRLBool(id value) { return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : NO; }
static double SGRLDouble(id value) { return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0; }

static UIColor *SGRLColorFromHex(NSString *hex) {
    if (hex.length < 6) return nil;
    unsigned int value = 0;
    NSScanner *scanner = [NSScanner scannerWithString:[hex stringByReplacingOccurrencesOfString:@"#" withString:@""]];
    if (![scanner scanHexInt:&value]) return nil;
    return [UIColor colorWithRed:((value >> 16) & 0xff) / 255.0 green:((value >> 8) & 0xff) / 255.0
                            blue:(value & 0xff) / 255.0 alpha:1];
}

static NSString *SGRLHexFromColor(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return nil;
    return [NSString stringWithFormat:@"%02X%02X%02X", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}

static CGPoint SGRLPoint(id value) {
    if ([value isKindOfClass:NSArray.class] && [value count] >= 2) return CGPointMake([value[0] doubleValue], [value[1] doubleValue]);
    if ([value isKindOfClass:NSString.class]) {
        NSArray *parts = [(NSString *)value componentsSeparatedByString:@","];
        if (parts.count >= 2) return CGPointMake([parts[0] doubleValue], [parts[1] doubleValue]);
    }
    return CGPointZero;
}

static NSArray *SGRLPointJSON(CGPoint point) { return @[@(point.x), @(point.y)]; }

static CGSize SGRLSize(id value) {
    if ([value isKindOfClass:NSArray.class] && [value count] >= 2) return CGSizeMake([value[0] doubleValue], [value[1] doubleValue]);
    return CGSizeZero;
}

static NSURL *SGRLURL(id value) {
    NSString *string = SGRLString(value);
    if (!string.length) return nil;
    return [string hasPrefix:@"/"] ? [NSURL fileURLWithPath:string] : [NSURL URLWithString:string];
}

static NSURL *SGRLookStore(void) {
    static NSURL *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        store = [[support URLByAppendingPathComponent:@"Spour/Looks" isDirectory:YES] URLByStandardizingPath];
        [NSFileManager.defaultManager createDirectoryAtURL:store withIntermediateDirectories:YES attributes:nil error:NULL];
    });
    return store;
}

static NSArray<NSURL *> *SGRLookFiles(void) {
    return [NSFileManager.defaultManager contentsOfDirectoryAtURL:SGRLookStore()
                                      includingPropertiesForKeys:nil
                                                         options:NSDirectoryEnumerationSkipsHiddenFiles
                                                           error:NULL] ?: @[];
}

static SGLook *SGRLookFromFile(NSURL *file) {
    NSData *data = [NSData dataWithContentsOfURL:file];
    if (!data) return nil;
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
    return [SGLook lookFromJSON:json];
}

static NSDictionary *SGRLookDefaults(void) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:@"spotifyglass.redesign.look.chosen"];
    return [value isKindOfClass:NSDictionary.class] ? value : @{};
}

static NSString *SGRLookChosenKey(SGLookList *list) {
    if (!list.looks.count) return nil;
    NSDictionary *chosen = SGRLookDefaults();
    NSString *key = [NSString stringWithFormat:@"%@.%@", list.looks.firstObject.kind ?: @"", list.looks.firstObject.spotifyID ?: @""];
    id value = chosen[key];
    if ([value isKindOfClass:NSString.class] && [list lookWithIdentifier:value]) return value;
    return list.best.identifier ?: list.looks.firstObject.identifier;
}

static void SGRLookSetChosen(SGLook *look) {
    if (!look.identifier) return;
    NSMutableDictionary *chosen = [SGRLookDefaults() mutableCopy];
    NSString *key = [NSString stringWithFormat:@"%@.%@", look.kind ?: @"", look.spotifyID ?: @""];
    chosen[key] = look.identifier;
    [NSUserDefaults.standardUserDefaults setObject:chosen forKey:@"spotifyglass.redesign.look.chosen"];
}

#pragma mark - SGLookPicture

@implementation SGLookPicture

+ (instancetype)pictureFromJSON:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGLookPicture *picture = [SGLookPicture new];
    picture.identifier = SGRLString(json[@"id"]) ?: SGRLString(json[@"identifier"]);
    picture.contentHash = SGRLString(json[@"hash"]) ?: SGRLString(json[@"contentHash"]);
    picture.url = SGRLURL(json[@"url"]);
    picture.poster = SGRLURL(json[@"poster"]);
    picture.video = SGRLBool(json[@"video"]);
    picture.size = SGRLSize(json[@"size"]);
    picture.durationMs = SGRLInteger(json[@"durationMs"]);
    picture.bytes = SGRLInteger(json[@"bytes"]);
    picture.color = SGRLColorFromHex(SGRLString(json[@"color"]));
    picture.focus = SGRLPoint(json[@"focus"]);
    return picture;
}

- (NSDictionary *)JSONObject {
    NSMutableDictionary *json = [NSMutableDictionary dictionary];
    if (self.identifier) json[@"id"] = self.identifier;
    if (self.contentHash) json[@"hash"] = self.contentHash;
    if (self.url) json[@"url"] = self.url.absoluteString;
    if (self.poster) json[@"poster"] = self.poster.absoluteString;
    json[@"video"] = @(self.video);
    json[@"size"] = @[@(self.size.width), @(self.size.height)];
    json[@"durationMs"] = @(self.durationMs);
    json[@"bytes"] = @(self.bytes);
    if (self.color) json[@"color"] = SGRLHexFromColor(self.color);
    json[@"focus"] = SGRLPointJSON(self.focus);
    return json;
}

@end

#pragma mark - SGLookShader

@implementation SGLookShader

+ (instancetype)shaderFromJSON:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGLookShader *shader = [SGLookShader new];
    shader.identifier = SGRLString(json[@"id"]) ?: SGRLString(json[@"identifier"]);
    shader.contentHash = SGRLString(json[@"hash"]);
    shader.name = SGRLString(json[@"name"]);
    shader.presetID = SGRLString(json[@"presetID"]);
    shader.presetVersion = SGRLInteger(json[@"presetVersion"]);
    shader.uses = [json[@"uses"] isKindOfClass:NSArray.class] ? json[@"uses"] : nil;
    return shader;
}

- (NSDictionary *)JSONObject {
    NSMutableDictionary *json = [NSMutableDictionary dictionary];
    if (self.identifier) json[@"id"] = self.identifier;
    if (self.contentHash) json[@"hash"] = self.contentHash;
    if (self.name) json[@"name"] = self.name;
    if (self.presetID) json[@"presetID"] = self.presetID;
    json[@"presetVersion"] = @(self.presetVersion);
    if (self.uses) json[@"uses"] = self.uses;
    return json;
}

@end

#pragma mark - SGLookLogo

@implementation SGLookLogo

+ (instancetype)logoFromJSON:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGLookLogo *logo = [SGLookLogo new];
    logo.identifier = SGRLString(json[@"id"]) ?: SGRLString(json[@"identifier"]);
    logo.url = SGRLURL(json[@"url"]);
    logo.pixels = SGRLSize(json[@"pixels"]);
    logo.animated = SGRLBool(json[@"animated"]);
    logo.background = SGRLBool(json[@"background"]);
    logo.dark = SGRLBool(json[@"dark"]);
    logo.size = SGRLDouble(json[@"size"]);
    logo.offset = SGRLPoint(json[@"offset"]);
    logo.shader = [SGLookShader shaderFromJSON:json[@"shader"]];
    return logo;
}

- (NSDictionary *)JSONObject {
    NSMutableDictionary *json = [NSMutableDictionary dictionary];
    if (self.identifier) json[@"id"] = self.identifier;
    if (self.url) json[@"url"] = self.url.absoluteString;
    json[@"pixels"] = @[@(self.pixels.width), @(self.pixels.height)];
    json[@"animated"] = @(self.animated);
    json[@"background"] = @(self.background);
    json[@"dark"] = @(self.dark);
    json[@"size"] = @(self.size);
    json[@"offset"] = SGRLPointJSON(self.offset);
    if (self.shader) json[@"shader"] = [self.shader JSONObject];
    return json;
}

@end

#pragma mark - SGLook

@implementation SGLook

+ (instancetype)lookFromJSON:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGLook *look = [SGLook new];
    look.identifier = SGRLString(json[@"id"]) ?: SGRLString(json[@"identifier"]);
    look.versionID = SGRLString(json[@"versionID"]);
    look.version = SGRLInteger(json[@"version"]);
    look.kind = SGRLString(json[@"kind"]);
    look.spotifyID = SGRLString(json[@"spotifyID"]);
    look.name = SGRLString(json[@"name"]);
    look.artist = SGRLString(json[@"artist"]);
    look.authorName = SGRLString(json[@"author"]);
    look.byChroma = SGRLBool(json[@"byChroma"]);
    look.own = SGRLBool(json[@"own"]);
    look.hearts = SGRLInteger(json[@"hearts"]);
    look.hearted = SGRLBool(json[@"hearted"]);
    look.logoHidden = SGRLBool(json[@"logoHidden"]);
    look.key = SGRLString(json[@"key"]);
    look.keyColor = SGRLColorFromHex(SGRLString(json[@"keyColor"]));
    look.preview = SGRLURL(json[@"preview"]);
    look.state = SGRLString(json[@"state"]);
    look.note = SGRLString(json[@"note"]);
    look.json = json;
    id published = json[@"publishedAt"], updated = json[@"updatedAt"];
    if ([published isKindOfClass:NSNumber.class]) look.publishedAt = [NSDate dateWithTimeIntervalSince1970:[published doubleValue]];
    if ([updated isKindOfClass:NSNumber.class]) look.updatedAt = [NSDate dateWithTimeIntervalSince1970:[updated doubleValue]];
    look.picture = [SGLookPicture pictureFromJSON:json[@"picture"]];
    look.logo = [SGLookLogo logoFromJSON:json[@"logo"]];
    NSMutableArray *versions = [NSMutableArray array];
    for (NSDictionary *entry in json[@"versions"]) {
        SGLook *version = [SGLook lookFromJSON:entry];
        if (version) [versions addObject:version];
    }
    look.versions = versions.count ? versions : nil;
    return look;
}

- (SGLook *)lookWithHearts:(NSInteger)hearts hearted:(BOOL)hearted {
    self.hearts = hearts;
    self.hearted = hearted;
    return self;
}

- (NSDictionary *)JSONObject {
    NSMutableDictionary *json = [NSMutableDictionary dictionary];
    void (^put)(NSString *, id) = ^(NSString *key, id value) { if (value) json[key] = value; };
    put(@"id", self.identifier);
    put(@"versionID", self.versionID);
    json[@"version"] = @(self.version);
    put(@"kind", self.kind);
    put(@"spotifyID", self.spotifyID);
    put(@"name", self.name);
    put(@"artist", self.artist);
    put(@"author", self.authorName);
    json[@"byChroma"] = @(self.byChroma);
    json[@"own"] = @(self.own);
    json[@"hearts"] = @(self.hearts);
    json[@"hearted"] = @(self.hearted);
    json[@"logoHidden"] = @(self.logoHidden);
    put(@"key", self.key);
    put(@"keyColor", self.keyColor ? SGRLHexFromColor(self.keyColor) : nil);
    put(@"preview", self.preview.absoluteString);
    put(@"state", self.state);
    put(@"note", self.note);
    if (self.publishedAt) json[@"publishedAt"] = @(self.publishedAt.timeIntervalSince1970);
    if (self.updatedAt) json[@"updatedAt"] = @(self.updatedAt.timeIntervalSince1970);
    if (self.picture) json[@"picture"] = [self.picture JSONObject];
    if (self.logo) json[@"logo"] = [self.logo JSONObject];
    return json;
}

@end

#pragma mark - SGLookList

@implementation SGLookList

- (SGLook *)lookWithIdentifier:(NSString *)identifier {
    if (!identifier) return nil;
    for (SGLook *look in self.looks) if ([look.identifier isEqualToString:identifier] || [look.versionID isEqualToString:identifier]) return look;
    return nil;
}

@end

#pragma mark - SGLookDraft

@implementation SGLookDraft

- (instancetype)init {
    if ((self = [super init])) {
        _logoSize = 0.22;
        _focus = CGPointMake(0.5, 0.5);
    }
    return self;
}

@end

#pragma mark - SGLookCustomExtras

@implementation SGLookCustomExtras
@end

#pragma mark - SGLookRefusal

@implementation SGLookRefusal
@end

#pragma mark - SGRLookResolution

@implementation SGRLookResolution

- (instancetype)init {
    if ((self = [super init])) {
        _logoSize = 0.22;
        _focus = CGPointMake(0.5, 0.5);
    }
    return self;
}

- (NSString *)signature {
    return [NSString stringWithFormat:@"%ld|%@|%@|%@|%.3f|%.3f,%.3f|%.3f,%.3f|%d|%@",
            (long)self.mode, self.look.identifier ?: @"", self.look.versionID ?: @"",
            self.custom.key ?: self.logo.identifier ?: @"", self.logoSize,
            self.focus.x, self.focus.y, self.logoOffset.x, self.logoOffset.y,
            self.logoHidden, self.keyColor ? SGRLHexFromColor(self.keyColor) : @""];
}

- (BOOL)drawsLike:(SGRLookResolution *)other {
    return other && [self.signature isEqualToString:other.signature];
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<SGRLookResolution %@>", self.signature];
}

@end

#pragma mark - SGRLookPin

@implementation SGRLookPin

- (void)setResolution:(SGRLookResolution *)resolution {
    _resolution = resolution;
    self.generation += 1;
    self.at = CACurrentMediaTime();
    if (self.changed) self.changed();
    for (id observer in self.observers) {
        SEL selector = NSSelectorFromString(@"lookPinChanged:");
        if (![observer respondsToSelector:selector]) continue;
        void (*call)(id, SEL, id) = (void (*)(id, SEL, id))[observer methodForSelector:selector];
        call(observer, selector, self);
    }
    self.notified = resolution;
}

@end

#pragma mark - SGRLookPreviews

@interface SGRLookPreviews ()
@property (nonatomic, weak) UIScrollView *scroll;
@property (nonatomic, copy) NSArray *cards;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic) NSTimeInterval lastShader;
@property (nonatomic) NSTimeInterval spent;
@property (nonatomic) NSUInteger steps;
@property (nonatomic) BOOL overBudget;
@property (nonatomic) BOOL stopped;
@property (nonatomic) BOOL background;
@property (nonatomic, copy) NSArray *observers;
@end

@interface SGRLookPreviewsTarget : NSObject
@property (nonatomic, weak) SGRLookPreviews *owner;
- (void)tick:(CADisplayLink *)link;
@end

@implementation SGRLookPreviewsTarget
- (void)tick:(CADisplayLink *)link { [self.owner update]; }
@end

@implementation SGRLookPreviews

- (instancetype)initWithScroll:(UIScrollView *)scroll {
    if ((self = [super init])) {
        _scroll = scroll;
        _observers = @[];
    }
    return self;
}

- (void)dealloc { [self stop]; }

- (void)setCards:(NSArray *)cards {
    _cards = [cards copy];
    [self update];
}

- (void)stop {
    self.stopped = YES;
    [self.link invalidate];
    self.link = nil;
}

- (void)update {
    if (self.stopped || !self.cards.count) return;
    NSTimeInterval now = CACurrentMediaTime();
    if (now - self.lastShader < 1.0 / 30.0) return;
    self.lastShader = now;
    if (!self.link) {
        SGRLookPreviewsTarget *target = [SGRLookPreviewsTarget new];
        target.owner = self;
        self.link = [CADisplayLink displayLinkWithTarget:target selector:@selector(tick:)];
        [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
    }
    // Each visible card gets one shader step; past the budget the previews rest until they scroll.
    CGRect visible = self.scroll ? self.scroll.bounds : CGRectZero;
    for (id card in self.cards) {
        if (![card isKindOfClass:UIView.class]) continue;
        if (self.scroll && !CGRectIntersectsRect(visible, [(UIView *)card frame])) continue;
        SEL step = NSSelectorFromString(@"stepShaderAt:");
        if (![card respondsToSelector:step]) continue;
        BOOL (*call)(id, SEL, double) = (BOOL (*)(id, SEL, double))[card methodForSelector:step];
        if (self.overBudget || !call(card, step, now)) continue;
        self.steps += 1;
        self.spent += 1.0 / 30.0;
        if (self.spent > 8) self.overBudget = YES;
    }
}

@end

#pragma mark - SGRLookTile

@interface SGRLookTile ()
@property (nonatomic) BOOL custom;
@property (nonatomic, strong) UIImageView *picture;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *countLabel;
@property (nonatomic, strong) UIButton *heartButton;
@property (nonatomic, strong) UIButton *makeButton;
@property (nonatomic, strong) UIButton *editButton;
@property (nonatomic, strong) UIView *badgeView;
@end

@implementation SGRLookTile

- (instancetype)initCustom:(BOOL)custom {
    if ((self = [super initWithFrame:CGRectZero])) {
        _custom = custom;
        _picture = [[UIImageView alloc] initWithFrame:CGRectZero];
        _picture.contentMode = UIViewContentModeScaleAspectFill;
        _picture.clipsToBounds = YES;
        _picture.layer.cornerRadius = SGRRadiusCard;
        _picture.layer.cornerCurve = kCACornerCurveContinuous;
        _picture.userInteractionEnabled = NO;
        [self addSubview:_picture];
        _nameLabel = [self labelWithFont:SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityMedium)];
        _countLabel = [self labelWithFont:SGRFont(UIFontTextStyleCaption2, UIFontWeightRegular, UIContentSizeCategoryAccessibilityMedium)];
        _countLabel.textColor = SGRTertiary();
        _heartButton = [self button:@"heart"];
        [_heartButton addTarget:self action:@selector(tappedHeart) forControlEvents:UIControlEventTouchUpInside];
        _makeButton = [self button:@"wand.and.stars"];
        [_makeButton addTarget:self action:@selector(tappedMake) forControlEvents:UIControlEventTouchUpInside];
        _editButton = [self button:@"ellipsis"];
        [_editButton addTarget:self action:@selector(tappedEdit) forControlEvents:UIControlEventTouchUpInside];
        _badgeView = [[UIView alloc] initWithFrame:CGRectZero];
        _badgeView.backgroundColor = SGRAccent();
        _badgeView.layer.cornerRadius = 4;
        _badgeView.hidden = YES;
        [self addSubview:_badgeView];
    }
    return self;
}

- (UILabel *)labelWithFont:(UIFont *)font {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.font = font;
    label.textColor = SGRPrimary();
    label.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:label];
    return label;
}

- (UIButton *)button:(NSString *)symbol {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    button.tintColor = SGRSecondary();
    [self addSubview:button];
    return button;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    self.picture.frame = CGRectMake(0, 0, width, width);
    self.nameLabel.frame = CGRectMake(0, width + 6, width, 16);
    self.countLabel.frame = CGRectMake(0, width + 22, width, 14);
    self.heartButton.frame = CGRectMake(width - 30, 4, 26, 26);
    self.makeButton.frame = CGRectMake(width - 30, width - 32, 26, 26);
    self.editButton.frame = CGRectMake(width - 30, width - 60, 26, 26);
    self.badgeView.frame = CGRectMake(4, 4, 8, 8);
}

- (void)setLook:(SGLook *)look {
    _look = look;
    self.nameLabel.text = look.name ?: look.artist ?: @"Look";
    self.countLabel.text = look.authorName ?: look.kind;
    __weak typeof(self) weakSelf = self;
    if (look.picture.url) {
        SGRLoadArtwork(look.picture.url, ^(UIImage *image, NSError *error) { weakSelf.picture.image = image; });
    } else if (look.picture.color) {
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(120, 120)];
        self.picture.image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [look.picture.color setFill];
            UIRectFill(CGRectMake(0, 0, 120, 120));
        }];
    }
    self.badgeView.hidden = !look.own;
}

- (void)showHearts:(NSInteger)hearts hearted:(BOOL)hearted {
    self.countLabel.text = hearts > 0 ? [NSString stringWithFormat:@"%ld hearts", (long)hearts] : self.countLabel.text;
    [self.heartButton setImage:[UIImage systemImageNamed:hearted ? @"heart.fill" : @"heart"] forState:UIControlStateNormal];
    self.heartButton.tintColor = hearted ? SGRAccent() : SGRSecondary();
}

- (void)setChosen:(BOOL)chosen {
    _chosen = chosen;
    self.layer.borderWidth = chosen ? 2 : 0;
    self.layer.borderColor = SGRAccent().CGColor;
    self.layer.cornerRadius = SGRRadiusCard + 2;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.7 : 1;
}

- (void)setEdit:(void (^)(void))edit {
    _edit = [edit copy];
    self.editButton.hidden = !edit;
}

- (void)tappedHeart { if (self.heart) self.heart(); }
- (void)tappedMake { if (self.make) self.make(); }
- (void)tappedEdit { if (self.edit) self.edit(); }

+ (NSString *)editTitle { return @"Edit Look"; }

@end

#pragma mark - SGRLookSheetItem

@implementation SGRLookSheetItem
@end

#pragma mark - SGRLookService

static SGRLookServiceHandler SGRLookHandler;

void SGRSetLookServiceHandler(SGRLookServiceHandler handler) {
    SGRLookHandler = [handler copy];
}

@interface SGRLookService ()
+ (BOOL)askHandler:(NSString *)path query:(NSDictionary *)query answer:(void (^)(id json, NSError *error))answer;
+ (SGLookList *)listFromJSON:(id)json;
@end

@implementation SGRLookService

// Server hook: with a handler set, every look request goes out through it (Chroma's would be a
// chroma.pw request here). Without one the phone answers from its own store below.
+ (BOOL)askHandler:(NSString *)path query:(NSDictionary *)query answer:(void (^)(id json, NSError *error))answer {
    if (!SGRLookHandler) return NO;
    SGRLookHandler(path, query ?: @{}, ^(id json, NSError *error) {
        if (answer) answer(json, error);
    });
    return YES;
}

+ (void)fetchListForKind:(NSString *)kind spotifyID:(NSString *)spotifyID account:(NSString *)account completion:(void (^)(SGLookList *, NSError *))completion {
    NSDictionary *query = @{@"kind": kind ?: @"", @"spotifyID": spotifyID ?: @"", @"account": account ?: @""};
    if ([self askHandler:@"looks" query:query answer:^(id json, NSError *error) {
        SGLookList *list = [self listFromJSON:json];
        if (completion) completion(list, error);
    }]) return;

    // The local half of the pipeline: the looks kept on the phone, for this item.
    NSMutableArray<SGLook *> *looks = [NSMutableArray array];
    for (NSURL *file in SGRLookFiles()) {
        if (![file.pathExtension isEqualToString:@"json"]) continue;
        SGLook *look = SGRLookFromFile(file);
        if (!look) continue;
        if (kind.length && look.kind.length && ![look.kind isEqualToString:kind]) continue;
        if (spotifyID.length && look.spotifyID.length && ![look.spotifyID isEqualToString:spotifyID]) continue;
        [looks addObject:look];
    }
    [looks sortUsingComparator:^NSComparisonResult(SGLook *a, SGLook *b) {
        if (a.hearts != b.hearts) return a.hearts > b.hearts ? NSOrderedAscending : NSOrderedDescending;
        return [(b.publishedAt ?: NSDate.distantPast) compare:(a.publishedAt ?: NSDate.distantPast)];
    }];
    SGLookList *list = [SGLookList new];
    list.looks = looks;
    list.best = looks.firstObject;
    list.account = account;
    list.fetched = [NSDate date];
    list.chosen = SGRLookChosenKey(list);
    if (completion) completion(list, nil);
}

+ (SGLookList *)listFromJSON:(id)json {
    SGLookList *list = [SGLookList new];
    NSDictionary *body = [json isKindOfClass:NSDictionary.class] ? json : nil;
    list.body = body;
    list.etag = SGRLString(body[@"etag"]);
    list.account = SGRLString(body[@"account"]);
    list.chosen = SGRLString(body[@"chosen"]);
    list.stub = SGRLBool(body[@"stub"]);
    NSMutableArray *looks = [NSMutableArray array];
    for (NSDictionary *entry in body[@"looks"]) {
        SGLook *look = [SGLook lookFromJSON:entry];
        if (look) [looks addObject:look];
    }
    list.looks = looks;
    list.best = [SGLook lookFromJSON:body[@"best"]] ?: looks.firstObject;
    return list;
}

+ (void)shareDraft:(SGLookDraft *)draft completion:(void (^)(SGLook *, SGLookRefusal *))completion {
    NSDictionary *query = @{@"kind": draft.kind ?: @"", @"spotifyID": draft.spotifyID ?: @""};
    // The local save. A handler, when there is one, is told after it, so a server copy can follow.
    SGLook *look = [SGLook new];
    look.identifier = NSUUID.UUID.UUIDString;
    look.versionID = @"1";
    look.version = 1;
    look.kind = draft.kind;
    look.spotifyID = draft.spotifyID;
    look.name = draft.name ?: draft.artist ?: @"My Look";
    look.artist = draft.artist;
    look.own = YES;
    look.key = draft.key;
    look.keyColor = nil;
    look.publishedAt = [NSDate date];
    look.updatedAt = look.publishedAt;
    look.picture = [SGLookPicture pictureFromJSON:draft.picture];
    if (!look.picture && draft.pictureFile) {
        look.picture = [SGLookPicture new];
        look.picture.url = draft.pictureFile;
    }
    look.logo = [SGLookLogo logoFromJSON:draft.logo];
    if (!look.logo && draft.logoFile) {
        look.logo = [SGLookLogo new];
        look.logo.url = draft.logoFile;
    }
    if (look.logo) {
        look.logo.size = draft.logoSize;
        look.logo.offset = draft.logoOffset;
    }
    NSURL *file = [SGRLookStore() URLByAppendingPathComponent:[look.identifier stringByAppendingPathExtension:@"json"]];
    NSData *data = [NSJSONSerialization dataWithJSONObject:[look JSONObject] options:NSJSONWritingPrettyPrinted error:NULL];
    [data writeToURL:file atomically:YES];
    [NSNotificationCenter.defaultCenter postNotificationName:SGRLooksChangedNotification object:look];

    SGLookRefusal *refusal = nil;
    if (!look.picture) {
        refusal = [SGLookRefusal new];
        refusal.code = @"picture";
        refusal.message = @"A look needs a picture.";
    }
    if (completion) completion(refusal ? nil : look, refusal);
    [self askHandler:@"share" query:query answer:^(id json, NSError *error) {}];
}

+ (void)heartLook:(SGLook *)look hearted:(BOOL)hearted completion:(void (^)(BOOL))completion {
    look.hearted = hearted;
    look.hearts = MAX(0, look.hearts + (hearted ? 1 : -1));
    if (look.identifier) {
        NSURL *file = [SGRLookStore() URLByAppendingPathComponent:[look.identifier stringByAppendingPathExtension:@"json"]];
        NSDictionary *json = [look JSONObject];
        NSData *data = [NSJSONSerialization dataWithJSONObject:json options:0 error:NULL];
        [data writeToURL:file atomically:YES];
    }
    [NSNotificationCenter.defaultCenter postNotificationName:SGRLooksChangedNotification object:look];
    if (completion) completion(YES);
}

@end

#pragma mark - SGRLookSheet

@interface SGRLookSheet () <UIScrollViewDelegate>
@property (nonatomic, strong) SGRLookSheetItem *item;
@property (nonatomic) NSInteger segment;
@property (nonatomic, strong) UISegmentedControl *segments;
@property (nonatomic, strong) UIScrollView *strip;
@property (nonatomic, strong) NSArray<SGRLookTile *> *tiles;
@property (nonatomic, strong) SGRLookPreviews *previews;
@property (nonatomic, strong) SGLookList *list;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UILabel *empty;
@end

@implementation SGRLookSheet

- (instancetype)initWithItem:(SGRLookSheetItem *)item segment:(NSInteger)segment {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _item = item;
        _segment = segment;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.title = self.item.title ?: @"Look";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];

    self.segments = [[UISegmentedControl alloc] initWithItems:@[@"Looks", @"Logo", @"Shader"]];
    self.segments.selectedSegmentIndex = MIN(MAX(0, self.segment), 2);
    [self.segments addTarget:self action:@selector(segmentChanged) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.segments];

    self.strip = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.strip.showsHorizontalScrollIndicator = NO;
    self.strip.delegate = self;
    [self.view addSubview:self.strip];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = [UIColor whiteColor];
    [self.view addSubview:self.spinner];
    [self.spinner startAnimating];

    self.empty = [[UILabel alloc] initWithFrame:CGRectZero];
    self.empty.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryAccessibilityMedium);
    self.empty.textColor = SGRSecondary();
    self.empty.textAlignment = NSTextAlignmentCenter;
    self.empty.numberOfLines = 0;
    [self.view addSubview:self.empty];

    self.previews = [[SGRLookPreviews alloc] initWithScroll:self.strip];
    [self fetch];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width;
    self.segments.frame = CGRectMake(16, self.view.safeAreaInsets.top + 8, width - 32, 32);
    CGFloat top = CGRectGetMaxY(self.segments.frame) + 12;
    self.strip.frame = CGRectMake(0, top, width, 190);
    self.spinner.center = CGPointMake(width / 2, top + 80);
    self.empty.frame = CGRectMake(24, top + 60, width - 48, 60);
}

- (void)segmentChanged {
    self.segment = self.segments.selectedSegmentIndex;
    [self fetch];
}

- (void)fetch {
    __weak typeof(self) weakSelf = self;
    [SGRLookService fetchListForKind:self.item.kind spotifyID:self.item.spotifyID account:nil completion:^(SGLookList *list, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf.spinner stopAnimating];
            weakSelf.list = list;
            [weakSelf build];
        });
    }];
}

- (void)build {
    for (SGRLookTile *tile in self.tiles) [tile removeFromSuperview];
    NSMutableArray *tiles = [NSMutableArray array];
    CGFloat x = 16;
    for (SGLook *look in self.list.looks) {
        SGRLookTile *tile = [[SGRLookTile alloc] initCustom:look.own];
        tile.frame = CGRectMake(x, 0, 124, 180);
        [tile setLook:look];
        [tile showHearts:look.hearts hearted:look.hearted];
        [tile setChosen:[look.identifier isEqualToString:self.list.chosen]];
        __weak typeof(self) weakSelf = self;
        tile.heart = ^{ [weakSelf heart:look]; };
        tile.make = ^{ [weakSelf use:look]; };
        [self.strip addSubview:tile];
        [tiles addObject:tile];
        x += 132;
    }
    self.tiles = tiles;
    self.strip.contentSize = CGSizeMake(MAX(x, self.strip.bounds.size.width), 180);
    self.empty.text = tiles.count ? nil : @"No looks yet. Make one from the editor.";
    self.empty.hidden = tiles.count > 0;
    [self.previews setCards:tiles];
}

- (void)heart:(SGLook *)look {
    [SGRLookService heartLook:look hearted:!look.hearted completion:^(BOOL ok) { [self build]; }];
}

- (void)use:(SGLook *)look {
    SGRLookSetChosen(look);
    [NSNotificationCenter.defaultCenter postNotificationName:SGRLooksChangedNotification object:look];
    SGRLookEditor *editor = [[SGRLookEditor alloc] initWithItem:self.item editing:look];
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)dealloc { [self.previews stop]; }

@end

#pragma mark - SGRLookEditor

@interface SGRLookEditor ()
@property (nonatomic, strong) SGRLookSheetItem *item;
@property (nonatomic, strong) SGLook *editing;
@property (nonatomic, strong) UIImageView *picture;
@property (nonatomic, strong) UIImageView *logo;
@property (nonatomic, strong) UISlider *sizeSlider;
@property (nonatomic, strong) UILabel *status;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic) CGFloat logoSize;
@property (nonatomic) CGPoint logoOffset;
@property (nonatomic, strong) UIColor *keyColor;
@end

@implementation SGRLookEditor

- (instancetype)initWithItem:(SGRLookSheetItem *)item editing:(SGLook *)editing {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _item = item;
        _editing = editing;
        _logoSize = editing.logo.size > 0 ? editing.logo.size : 0.22;
        _logoOffset = editing.logo.offset;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.title = self.editing.name ?: @"Look";

    self.picture = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.picture.contentMode = UIViewContentModeScaleAspectFit;
    self.picture.layer.cornerRadius = SGRRadiusArtwork;
    self.picture.clipsToBounds = YES;
    [self.view addSubview:self.picture];

    self.logo = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.logo.contentMode = UIViewContentModeScaleAspectFit;
    [self.view addSubview:self.logo];

    self.sizeSlider = [[UISlider alloc] initWithFrame:CGRectZero];
    self.sizeSlider.minimumValue = 0.05;
    self.sizeSlider.maximumValue = 0.6;
    self.sizeSlider.value = self.logoSize;
    [self.sizeSlider addTarget:self action:@selector(sizeChanged) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.sizeSlider];

    self.status = [[UILabel alloc] initWithFrame:CGRectZero];
    self.status.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightMedium, UIContentSizeCategoryAccessibilityMedium);
    self.status.textColor = SGRSecondary();
    self.status.text = @"Drag the logo, pinch to resize. Saved looks stay on this phone.";
    self.status.numberOfLines = 0;
    [self.view addSubview:self.status];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = [UIColor whiteColor];
    [self.view addSubview:self.spinner];

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Share" style:UIBarButtonItemStyleDone target:self action:@selector(share)];
    [self showPicture];
    [self showLogo];

    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
    [self.picture addGestureRecognizer:pan];
    self.picture.userInteractionEnabled = YES;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width;
    CGFloat top = self.view.safeAreaInsets.top + 8;
    CGFloat side = MIN(width - 32, self.view.bounds.size.height * 0.5);
    self.picture.frame = CGRectMake((width - side) / 2, top, side, side);
    [self placeLogo];
    self.sizeSlider.frame = CGRectMake(16, CGRectGetMaxY(self.picture.frame) + 16, width - 32, 28);
    self.status.frame = CGRectMake(16, CGRectGetMaxY(self.sizeSlider.frame) + 8, width - 32, 44);
    self.spinner.center = self.picture.center;
}

- (void)placeLogo {
    CGRect box = self.picture.frame;
    CGFloat side = box.size.width * self.logoSize;
    CGFloat x = box.origin.x + box.size.width * 0.5 + self.logoOffset.x * box.size.width - side / 2;
    CGFloat y = box.origin.y + box.size.height * 0.5 + self.logoOffset.y * box.size.height - side / 2;
    self.logo.frame = CGRectMake(x, y, side, side);
}

- (void)showPicture {
    UIImage *image = self.item.currentPicture ? self.item.currentPicture() : nil;
    if (!image && self.editing.picture.url.isFileURL) image = [UIImage imageWithContentsOfFile:self.editing.picture.url.path];
    if (!image && self.editing.picture.url) image = [UIImage imageWithData:[NSData dataWithContentsOfURL:self.editing.picture.url]];
    self.picture.image = image;
}

- (void)showLogo {
    NSURL *url = self.item.currentLogo ? self.item.currentLogo() : nil;
    if (!url) url = self.editing.logo.url;
    UIImage *image = nil;
    if (url.isFileURL) image = [UIImage imageWithContentsOfFile:url.path];
    else if (url) image = [UIImage imageWithData:[NSData dataWithContentsOfURL:url]];
    self.logo.image = image;
    self.logo.hidden = !image || self.editing.logoHidden;
}

- (void)sizeChanged {
    self.logoSize = self.sizeSlider.value;
    [self placeLogo];
}

- (void)dragged:(UIPanGestureRecognizer *)pan {
    CGPoint move = [pan translationInView:self.picture];
    CGRect box = self.picture.frame;
    if (box.size.width <= 0) return;
    self.logoOffset = CGPointMake(self.logoOffset.x + move.x / box.size.width, self.logoOffset.y + move.y / box.size.height);
    [pan setTranslation:CGPointZero inView:self.picture];
    [self placeLogo];
}

- (void)share {
    SGLookDraft *draft = [SGLookDraft new];
    draft.kind = self.item.kind;
    draft.spotifyID = self.item.spotifyID;
    draft.name = self.editing.name;
    draft.artist = self.item.appleArtist ?: self.item.artist;
    draft.pictureFile = self.editing.picture.url;
    draft.logoFile = self.editing.logo.url;
    draft.logoSize = self.logoSize;
    draft.logoOffset = self.logoOffset;
    draft.key = self.editing.key;
    [self.spinner startAnimating];
    [SGRLookService shareDraft:draft completion:^(SGLook *look, SGLookRefusal *refusal) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self.spinner stopAnimating];
            if (refusal) {
                self.status.text = refusal.message;
                return;
            }
            self.status.text = @"Saved.";
            if (self.item.makeLook) self.item.makeLook();
            [self.navigationController popViewControllerAnimated:YES];
        });
    }];
}

@end
