#import "Core/SGCore.h"
#import "SGRLogoKit.h"
#import "SGRLogoShader.h"
#import "SGRTokens.h"

BOOL SGRLogoOwnEnabled(void) { return SGFlag(SGRKeyLogoOwn, NO); }
BOOL SGRLogoOwnSharesEnabled(void) { return SGFlag(SGRKeyLogoOwnShares, NO); }

#pragma mark - helpers

static NSString *SGRLgString(id value) { return [value isKindOfClass:NSString.class] ? value : nil; }
static NSInteger SGRLgInteger(id value) { return [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0; }
static BOOL SGRLgBool(id value) { return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : NO; }
static NSURL *SGRLgURL(id value) {
    NSString *string = SGRLgString(value);
    if (!string.length) return nil;
    return [string hasPrefix:@"/"] ? [NSURL fileURLWithPath:string] : [NSURL URLWithString:string];
}

static NSURL *SGRLogoStore(void) {
    static NSURL *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        store = [[support URLByAppendingPathComponent:@"Spour/Logos" isDirectory:YES] URLByStandardizingPath];
        [NSFileManager.defaultManager createDirectoryAtURL:store withIntermediateDirectories:YES attributes:nil error:NULL];
    });
    return store;
}

static NSArray<NSURL *> *SGRLogoFiles(void) {
    return [NSFileManager.defaultManager contentsOfDirectoryAtURL:SGRLogoStore()
                                      includingPropertiesForKeys:nil
                                                         options:NSDirectoryEnumerationSkipsHiddenFiles
                                                           error:NULL] ?: @[];
}

#pragma mark - SGLogo

@implementation SGLogo

+ (instancetype)logoFromJSON:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGLogo *logo = [SGLogo new];
    logo.identifier = SGRLgString(json[@"id"]) ?: SGRLgString(json[@"identifier"]);
    logo.source = SGRLgString(json[@"source"]);
    logo.license = SGRLgString(json[@"license"]);
    logo.author = SGRLgString(json[@"author"]);
    logo.url = SGRLgURL(json[@"url"]);
    logo.page = SGRLgURL(json[@"page"]);
    if ([json[@"size"] isKindOfClass:NSArray.class] && [json[@"size"] count] >= 2) {
        logo.size = CGSizeMake([json[@"size"][0] doubleValue], [json[@"size"][1] doubleValue]);
    }
    logo.background = SGRLgBool(json[@"background"]);
    logo.dark = SGRLgBool(json[@"dark"]);
    logo.own = SGRLgBool(json[@"own"]);
    return logo;
}

- (NSDictionary *)JSONObject {
    NSMutableDictionary *json = [NSMutableDictionary dictionary];
    if (self.identifier) json[@"id"] = self.identifier;
    if (self.source) json[@"source"] = self.source;
    if (self.license) json[@"license"] = self.license;
    if (self.author) json[@"author"] = self.author;
    if (self.url) json[@"url"] = self.url.absoluteString;
    if (self.page) json[@"page"] = self.page.absoluteString;
    json[@"size"] = @[@(self.size.width), @(self.size.height)];
    json[@"background"] = @(self.background);
    json[@"dark"] = @(self.dark);
    json[@"own"] = @(self.own);
    return json;
}

@end

#pragma mark - SGLogoList

@implementation SGLogoList

- (SGLogo *)logoWithIdentifier:(NSString *)identifier {
    for (SGLogo *logo in self.logos) if ([logo.identifier isEqualToString:identifier]) return logo;
    return nil;
}

- (SGLogo *)firstForDarkPage { return [self firstForDarkPageFrom:self.logos]; }

- (SGLogo *)firstForDarkPageFrom:(NSArray<SGLogo *> *)logos {
    for (SGLogo *logo in logos) if (logo.dark) return logo;
    return logos.firstObject;
}

@end

#pragma mark - SGLogoRules

@implementation SGLogoRules

+ (instancetype)rulesFrom:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGLogoRules *rules = [SGLogoRules new];
    rules.version = SGRLgInteger(json[@"version"]);
    rules.url = SGRLgURL(json[@"url"]);
    NSMutableArray *points = [NSMutableArray array];
    for (id point in json[@"points"]) if ([point isKindOfClass:NSString.class]) [points addObject:point];
    rules.points = points;
    rules.accepted = [json[@"accepted"] isKindOfClass:NSNumber.class] ? json[@"accepted"] : nil;
    return rules;
}

@end

#pragma mark - SGLogoShaderPreset

@implementation SGLogoShaderPreset

+ (instancetype)presetFromJSON:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGLogoShaderPreset *preset = [SGLogoShaderPreset new];
    preset.identifier = SGRLgString(json[@"id"]) ?: SGRLgString(json[@"identifier"]);
    preset.version = SGRLgInteger(json[@"version"]);
    preset.title = SGRLgString(json[@"title"]);
    preset.keywords = SGRLgString(json[@"keywords"]);
    preset.tags = [json[@"tags"] isKindOfClass:NSArray.class] ? json[@"tags"] : nil;
    preset.manifest = [json[@"manifest"] isKindOfClass:NSDictionary.class] ? json[@"manifest"] : nil;
    NSArray *params = [json[@"params"] isKindOfClass:NSArray.class] ? json[@"params"] : nil;
    if (!params && [preset.manifest[@"params"] isKindOfClass:NSArray.class]) params = preset.manifest[@"params"];
    preset.params = params;
    preset.pad = [json[@"pad"] respondsToSelector:@selector(doubleValue)] ? [json[@"pad"] doubleValue] : 0;
    return preset;
}

+ (NSArray<SGLogoShaderPreset *> *)builtInPresets {
    SGLogoShaderPreset *none = [self presetFromJSON:@{@"id": @"none", @"title": @"None", @"keywords": @"plain still"}];
    none.manifest = @{@"name": @"None", @"params": @[]};
    NSMutableArray *presets = [NSMutableArray arrayWithObject:none];
    [presets addObjectsFromArray:[SGLogoShaderPreset catalogPresets]];
    return presets;
}

- (NSString *)labelOfParam:(NSString *)param {
    for (NSDictionary *entry in self.params) {
        if ([entry isKindOfClass:NSDictionary.class] && [entry[@"id"] isEqual:param]) return entry[@"label"] ?: param;
    }
    return param;
}

- (NSString *)labelOfOption:(NSString *)option {
    NSDictionary *labels = self.manifest[@"options"];
    return [labels isKindOfClass:NSDictionary.class] ? (labels[option] ?: option) : option;
}

- (BOOL)matches:(NSString *)text {
    if (!text.length) return YES;
    NSString *haystack = [[NSString stringWithFormat:@"%@ %@ %@", self.title ?: @"", self.keywords ?: @"", [self.tags componentsJoinedByString:@" "]] lowercaseString];
    return [haystack containsString:text.lowercaseString];
}

@end

#pragma mark - SGLogoShaderView

@interface SGLogoShaderView ()
@property (nonatomic, readwrite) BOOL drawing;
@property (nonatomic, readwrite) BOOL usingShader;
@property (nonatomic, readwrite) BOOL externalClock;
@property (nonatomic, readwrite) BOOL paused;
@property (nonatomic, readwrite) BOOL hearsPlayback;
@property (nonatomic, strong) UIImageView *imageView;
@property (nonatomic, strong) UIView *sweep;
@property (nonatomic, strong) CAMetalLayer *metalLayer;
@property (nonatomic, strong) SGRLogoShaderRenderer *renderer;
@property (nonatomic, strong) CADisplayLink *link;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *shaderName;
@property (nonatomic, copy) NSString *mslSource;
@property (nonatomic, strong) NSDictionary *manifest;
@property (nonatomic, strong) NSDictionary *values;
@property (nonatomic, strong) SGLogoShaderPreset *preset;
@property (nonatomic) BOOL resolveNeeded;
@property (nonatomic) double frameRate;
@property (nonatomic) double drawnAt;
@property (nonatomic) double started;
@property (nonatomic) double last;
@property (nonatomic) double phase;
@end

@implementation SGLogoShaderView

+ (Class)layerClass { return [CALayer class]; }

- (instancetype)initWithLogo:(UIImage *)logo key:(NSString *)key {
    if ((self = [super initWithFrame:CGRectZero])) {
        _key = [key copy];
        _pad = 0;
        [self common];
        self.picture = logo;
    }
    return self;
}

- (instancetype)initWithShader:(id)shader hash:(NSString *)hash logo:(UIImage *)logo key:(NSString *)key {
    if ((self = [self initWithLogo:logo key:key])) {
        if ([shader isKindOfClass:NSString.class]) {
            _shaderName = [shader copy];
        } else if ([shader isKindOfClass:NSDictionary.class]) {
            _preset = [SGLogoShaderPreset presetFromJSON:shader];
            _shaderName = _preset.identifier;
        }
        _resolveNeeded = YES;
    }
    return self;
}

- (instancetype)initWithPreset:(SGLogoShaderPreset *)preset values:(NSDictionary *)values logo:(UIImage *)logo key:(NSString *)key {
    if ((self = [self initWithLogo:logo key:key])) {
        _preset = preset;
        _shaderName = preset.identifier;
        _values = [values copy];
        _manifest = preset.manifest;
        _frameRate = [preset.manifest[@"fps"] doubleValue];
        _resolveNeeded = YES;
    }
    return self;
}

- (instancetype)initWithMSL:(NSString *)msl manifest:(NSDictionary *)manifest logo:(UIImage *)logo key:(NSString *)key {
    if ((self = [self initWithLogo:logo key:key])) {
        _mslSource = [msl copy];
        _manifest = manifest;
        _resolveNeeded = YES;
    }
    return self;
}

- (void)common {
    self.backgroundColor = [UIColor clearColor];
    self.clipsToBounds = YES;
    _imageView = [[UIImageView alloc] initWithFrame:self.bounds];
    _imageView.contentMode = UIViewContentModeScaleAspectFit;
    _imageView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_imageView];
    _sweep = [[UIView alloc] initWithFrame:CGRectZero];
    _sweep.backgroundColor = [UIColor colorWithWhite:1 alpha:0.18];
    [self addSubview:_sweep];
    _metalLayer = [CAMetalLayer layer];
    _metalLayer.hidden = YES;
    _metalLayer.opaque = NO;
    _metalLayer.contentsScale = UIScreen.mainScreen.nativeScale;
    [self.layer addSublayer:_metalLayer];
}

- (void)dealloc { [_link invalidate]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    self.imageView.frame = self.bounds;
    self.metalLayer.frame = self.bounds;
    CGFloat scale = self.window.screen.nativeScale ?: UIScreen.mainScreen.nativeScale;
    self.metalLayer.contentsScale = scale > 0 ? scale : 1;
    CGRect box = self.bounds;
    CGFloat x = box.origin.x + box.size.width * (0.1 + 0.8 * (0.5 + 0.5 * sin(self.phase)));
    self.sweep.frame = CGRectMake(x, box.origin.y, MAX(2, box.size.width * 0.08), box.size.height);
}

- (void)setPicture:(UIImage *)picture {
    _picture = picture;
    self.imageView.image = picture;
    [self.renderer setLogo:picture];
    [self setNeedsLayout];
}

// Compiles the shader the first time it is drawn. A named shader goes through the catalog (which
// caches its library); an own shader compiles on the catalog's device. A failure keeps the stand-in
// drawing and logs why.
- (void)resolveIfNeeded {
    if (!self.resolveNeeded) return;
    self.resolveNeeded = NO;
    SGRLogoShaderRenderer *renderer = nil;
    NSDictionary *manifest = self.manifest ?: self.preset.manifest;
    if (self.mslSource.length) {
        renderer = [[SGRLogoShaderRenderer alloc] initWithSource:self.mslSource manifest:manifest logo:self.picture];
    } else if (self.shaderName.length && ![self.shaderName isEqualToString:@"none"]) {
        renderer = [[SGRLogoShaderRenderer alloc] initWithShader:self.shaderName logo:self.picture];
    }
    if (renderer && !renderer.ready) {
        SGLog(@"logo shader %@: %@", self.shaderName ?: @"own", renderer.lastError ?: @"did not compile");
        renderer = nil;
    }
    renderer.values = self.values;
    renderer.accent = SGRAccent();
    self.renderer = renderer;
    self.usingShader = renderer.ready;
    self.metalLayer.hidden = !self.usingShader;
    self.imageView.hidden = self.usingShader;
    self.sweep.hidden = self.usingShader;
}

- (void)take:(NSString *)msl manifest:(NSDictionary *)manifest values:(NSDictionary *)values {
    self.mslSource = msl;
    self.manifest = manifest;
    self.values = values;
    self.resolveNeeded = YES;
    [self resolveIfNeeded];
    [self update];
}
- (void)setPresetValues:(NSDictionary *)values {
    self.values = values;
    self.renderer.values = values;
    [self update];
}
- (void)fail { self.drawing = NO; }
- (BOOL)allowed { return !self.paused && self.window != nil; }
- (BOOL)held { return self.paused; }

- (void)setDrawing:(BOOL)drawing {
    if (_drawing == drawing) return;
    _drawing = drawing;
    if (drawing) [self resolveIfNeeded];
    [self update];
    if (self.drawingChanged) self.drawingChanged();
}

- (void)update {
    BOOL run = self.drawing && [self allowed];
    if (run && !self.link) {
        SGLogoShaderTicker *ticker = [SGLogoShaderTicker new];
        ticker.view = self;
        self.link = [CADisplayLink displayLinkWithTarget:ticker selector:@selector(tick:)];
        [self.link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
        self.started = CACurrentMediaTime();
    } else if (!run && self.link) {
        [self.link invalidate];
        self.link = nil;
    }
}

- (void)tiltOn {}
- (void)conditionsChanged { [self update]; }
- (void)wentAway { self.paused = YES; [self update]; }
- (void)cameBack { self.paused = NO; [self update]; }

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self update];
}

- (void)setPaused:(BOOL)paused {
    _paused = paused;
    [self update];
}

- (void)setExternalClock:(BOOL)external { _externalClock = external; }
- (void)setHearsPlayback:(BOOL)hears { _hearsPlayback = hears; }

- (void)tick:(CADisplayLink *)link {
    double now = link.timestamp;
    double dt = self.last > 0 ? now - self.last : link.duration;
    self.last = now;
    [self pack:now - self.started dt:dt];
}

- (BOOL)onScreen { return self.window != nil; }

- (BOOL)drawAt:(double)time {
    self.phase = time;
    if (self.usingShader && self.renderer) {
        [self.renderer drawAtTime:time inLayer:self.metalLayer];
        return YES;
    }
    [self setNeedsLayout];
    return self.imageView.image != nil;
}

- (void)pack:(double)time dt:(double)dt {
    double rate = self.frameRate > 0 ? self.frameRate : 30;
    if (self.drawnAt > 0 && time - self.drawnAt < 1.0 / rate - 0.001) return;
    self.drawnAt = time;
    [self drawAt:time];
}

- (BOOL)render { return self.usingShader || self.imageView.image != nil; }

- (void)measured:(double)time {}

@end

#pragma mark - SGLogoShaderTicker

@implementation SGLogoShaderTicker
- (void)tick:(CADisplayLink *)link { [self.view tick:link]; }
@end

#pragma mark - SGLogoUpload

@implementation SGLogoUpload

+ (instancetype)uploadFrom:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGLogoUpload *upload = [SGLogoUpload new];
    upload.identifier = SGRLgString(json[@"id"]) ?: SGRLgString(json[@"identifier"]);
    upload.kind = SGRLgString(json[@"kind"]);
    upload.spotifyID = SGRLgString(json[@"spotifyID"]);
    upload.name = SGRLgString(json[@"name"]);
    upload.artist = SGRLgString(json[@"artist"]);
    upload.reason = SGRLgString(json[@"reason"]);
    upload.replaces = SGRLgString(json[@"replaces"]);
    upload.state = SGRLgInteger(json[@"state"]);
    upload.url = SGRLgURL(json[@"url"]);
    upload.width = SGRLgInteger(json[@"width"]);
    upload.height = SGRLgInteger(json[@"height"]);
    upload.picks = SGRLgInteger(json[@"picks"]);
    upload.animated = SGRLgBool(json[@"animated"]);
    upload.removalRequested = SGRLgBool(json[@"removalRequested"]);
    upload.removalDeclined = SGRLgBool(json[@"removalDeclined"]);
    return upload;
}

@end

#pragma mark - SGRLogoCard

@interface SGRLogoCard ()
@property (nonatomic, strong) UIImageView *tick;
@property (nonatomic, strong) UIImageView *picture;
@property (nonatomic, strong) UILabel *words;
@property (nonatomic) BOOL light;
@end

@implementation SGRLogoCard

- (instancetype)initWithLight:(BOOL)light {
    if ((self = [super initWithFrame:CGRectZero])) {
        _light = light;
        [self common];
    }
    return self;
}

- (instancetype)initSquare { return [self initWithLight:NO]; }

- (void)common {
    self.backgroundColor = self.light ? [UIColor colorWithWhite:0 alpha:0.06] : [UIColor colorWithWhite:1 alpha:0.08];
    self.layer.cornerRadius = SGRRadiusCard;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _picture = [[UIImageView alloc] initWithFrame:CGRectZero];
    _picture.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_picture];
    _words = [[UILabel alloc] initWithFrame:CGRectZero];
    _words.font = SGRFont(UIFontTextStyleCaption2, UIFontWeightMedium, UIContentSizeCategoryAccessibilityMedium);
    _words.textColor = self.light ? [UIColor blackColor] : SGRPrimary();
    _words.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_words];
    _tick = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill"]];
    _tick.tintColor = SGRAccent();
    _tick.hidden = YES;
    [self addSubview:_tick];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    self.picture.frame = CGRectInset(self.bounds, 12, 12);
    self.words.frame = CGRectMake(4, height - 22, width - 8, 16);
    self.tick.frame = CGRectMake(width - 24, 6, 18, 18);
}

- (void)setLogo:(SGLogo *)logo {
    _logo = logo;
    self.words.text = logo.author ?: logo.identifier;
    UIImage *image = nil;
    if (logo.url.isFileURL) image = [UIImage imageWithContentsOfFile:logo.url.path];
    else if (logo.url) image = [UIImage imageWithData:[NSData dataWithContentsOfURL:logo.url]];
    self.picture.image = image;
}

- (void)setChosen:(BOOL)chosen { self.tick.hidden = !chosen; }

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.7 : 1;
}

@end

#pragma mark - SGRLogoEffectTile

@interface SGRLogoEffectTile ()
@property (nonatomic, strong) UIView *stage;
@property (nonatomic, strong) UIImageView *backdrop;
@property (nonatomic, strong) UIImageView *logo;
@property (nonatomic, strong) UIImageView *symbol;
@property (nonatomic, strong) SGLogoShaderView *effect;
@property (nonatomic, strong) UILabel *name;
@end

@implementation SGRLogoEffectTile

- (instancetype)initWithPreset:(SGLogoShaderPreset *)preset own:(BOOL)own logo:(UIImage *)logo backdrop:(UIImage *)backdrop title:(NSString *)title {
    if ((self = [super initWithFrame:CGRectZero])) {
        _preset = preset;
        _own = own;
        _keywords = preset.keywords;
        _stage = [[UIView alloc] initWithFrame:CGRectZero];
        _stage.clipsToBounds = YES;
        _stage.layer.cornerRadius = SGRRadiusThumb;
        _stage.layer.cornerCurve = kCACornerCurveContinuous;
        [self addSubview:_stage];
        _backdrop = [[UIImageView alloc] initWithImage:backdrop];
        _backdrop.contentMode = UIViewContentModeScaleAspectFill;
        _backdrop.clipsToBounds = YES;
        [_stage addSubview:_backdrop];
        _effect = [[SGLogoShaderView alloc] initWithPreset:preset values:@{} logo:logo key:preset.identifier];
        [_stage addSubview:_effect];
        _logo = [[UIImageView alloc] initWithImage:logo];
        _logo.contentMode = UIViewContentModeScaleAspectFit;
        [_stage addSubview:_logo];
        _symbol = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:own ? @"person.crop.circle" : @"sparkles"]];
        _symbol.tintColor = SGRSecondary();
        [_stage addSubview:_symbol];
        _name = [[UILabel alloc] initWithFrame:CGRectZero];
        _name.font = SGRFont(UIFontTextStyleCaption2, UIFontWeightMedium, UIContentSizeCategoryAccessibilityMedium);
        _name.textColor = SGRPrimary();
        _name.textAlignment = NSTextAlignmentCenter;
        _name.text = title ?: preset.title;
        [self addSubview:_name];
        __weak typeof(self) weak = self;
        _effect.drawingChanged = ^{
            SGRLogoEffectTile *strong = weak;
            if (!strong) return;
            strong->_logo.hidden = strong->_effect.usingShader;
        };
    }
    return self;
}

- (void)setDrawing:(BOOL)drawing {
    [self.effect setDrawing:drawing];
    self.logo.hidden = self.effect.usingShader;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    self.stage.frame = CGRectMake(0, 0, width, width);
    self.backdrop.frame = self.stage.bounds;
    self.effect.frame = self.stage.bounds;
    self.logo.frame = CGRectInset(self.stage.bounds, width * 0.28, width * 0.28);
    self.symbol.frame = CGRectMake(6, 6, 16, 16);
    self.name.frame = CGRectMake(0, width + 4, width, 14);
}

- (void)setSelected:(BOOL)selected {
    [super setSelected:selected];
    self.layer.borderWidth = selected ? 2 : 0;
    self.layer.borderColor = SGRAccent().CGColor;
    self.layer.cornerRadius = SGRRadiusThumb + 2;
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.alpha = highlighted ? 0.7 : 1;
}

@end

#pragma mark - SGRLogoEffectPicker

@interface SGRLogoEffectPicker () <UITextFieldDelegate, UIScrollViewDelegate>
@property (nonatomic, strong) UIImage *logo;
@property (nonatomic, strong) UIImage *backdrop;
@property (nonatomic, copy) NSString *current;
@property (nonatomic, copy) void (^picked)(SGLogoShaderPreset *);
@property (nonatomic, strong) UISearchTextField *search;
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UILabel *empty;
@property (nonatomic, copy) NSArray<SGRLogoEffectTile *> *tiles;
@end

@implementation SGRLogoEffectPicker

- (instancetype)initWithLogo:(UIImage *)logo backdrop:(UIImage *)backdrop current:(NSString *)current picked:(void (^)(SGLogoShaderPreset *))picked {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _logo = logo;
        _backdrop = backdrop;
        _current = [current copy];
        _picked = [picked copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.title = @"Logo effect";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
    self.search = [[UISearchTextField alloc] initWithFrame:CGRectZero];
    self.search.placeholder = @"Search effects";
    self.search.delegate = self;
    self.search.returnKeyType = UIReturnKeyDone;
    [self.search addTarget:self action:@selector(filter) forControlEvents:UIControlEventEditingChanged];
    [self.view addSubview:self.search];
    self.scroll = [[UIScrollView alloc] initWithFrame:CGRectZero];
    self.scroll.delegate = self;
    [self.view addSubview:self.scroll];
    self.empty = [[UILabel alloc] initWithFrame:CGRectZero];
    self.empty.text = @"No effects match.";
    self.empty.textColor = SGRSecondary();
    self.empty.textAlignment = NSTextAlignmentCenter;
    self.empty.hidden = YES;
    [self.view addSubview:self.empty];
    [self buildTiles];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width;
    self.search.frame = CGRectMake(16, self.view.safeAreaInsets.top + 8, width - 32, 36);
    self.scroll.frame = CGRectMake(0, CGRectGetMaxY(self.search.frame) + 8, width, self.view.bounds.size.height - CGRectGetMaxY(self.search.frame) - 8);
    self.empty.frame = self.scroll.frame;
    [self layoutTiles];
}

- (void)buildTiles {
    NSMutableArray *tiles = [NSMutableArray array];
    for (SGLogoShaderPreset *preset in [SGLogoShaderPreset builtInPresets]) {
        SGRLogoEffectTile *tile = [[SGRLogoEffectTile alloc] initWithPreset:preset own:NO logo:self.logo backdrop:self.backdrop title:preset.title];
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self.scroll addSubview:tile];
        [tiles addObject:tile];
    }
    self.tiles = tiles;
}

- (void)layoutTiles {
    CGFloat width = self.view.bounds.size.width;
    CGFloat side = (width - 32 - 12) / 2;
    NSUInteger shown = 0;
    for (SGRLogoEffectTile *tile in self.tiles) {
        if (tile.hidden) continue;
        tile.frame = CGRectMake(16 + (shown % 2) * (side + 12), 8 + (shown / 2) * (side + 24), side, side + 20);
        shown++;
    }
    self.scroll.contentSize = CGSizeMake(width, 8 + ((shown + 1) / 2) * (side + 24));
    [self updateDrawing];
}

// Only the tiles on screen draw: each one compiles a different Metal shader and holds its own
// drawable, and a picker is 35 of them.
- (void)updateDrawing {
    CGRect visible = self.scroll.bounds;
    for (SGRLogoEffectTile *tile in self.tiles) {
        BOOL onScreen = !tile.hidden && CGRectIntersectsRect(visible, tile.frame);
        [tile setDrawing:onScreen];
    }
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView { [self updateDrawing]; }

- (void)filter {
    NSString *query = self.search.text;
    NSUInteger shown = 0;
    for (SGRLogoEffectTile *tile in self.tiles) {
        BOOL matches = [tile.preset matches:query];
        tile.hidden = !matches;
        if (matches) shown += 1;
    }
    self.empty.hidden = shown > 0;
    [self layoutTiles];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField { [textField resignFirstResponder]; return YES; }

- (void)tapped:(SGRLogoEffectTile *)tile {
    if (self.picked) self.picked(tile.preset);
    [self close];
}

- (void)close { [self.navigationController dismissViewControllerAnimated:YES completion:nil]; }

@end

#pragma mark - SGRLogoOwnShader

@interface SGRLogoOwnShader ()
@property (nonatomic, strong) NSDictionary *start;
@property (nonatomic, copy) void (^compiled)(NSDictionary *);
@property (nonatomic, strong) UITextView *source;
@property (nonatomic, strong) UITextView *manifest;
@property (nonatomic, strong) UILabel *problem;
@property (nonatomic, strong) UIButton *compileButton;
@property (nonatomic) BOOL busy;
@end

@implementation SGRLogoOwnShader

- (instancetype)initWithStart:(NSDictionary *)start compiled:(void (^)(NSDictionary *))compiled {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _start = start;
        _compiled = [compiled copy];
    }
    return self;
}

- (UITextView *)codeView:(NSString *)text {
    UITextView *view = [[UITextView alloc] initWithFrame:CGRectZero];
    view.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    view.textColor = [UIColor whiteColor];
    view.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
    view.text = text;
    view.layer.cornerRadius = SGRRadiusThumb;
    view.textContainerInset = UIEdgeInsetsMake(8, 8, 8, 8);
    [self.view addSubview:view];
    return view;
}

- (UILabel *)caption:(NSString *)text {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityMedium);
    label.textColor = SGRSecondary();
    [self.view addSubview:label];
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.title = @"Your shader";
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
    [self caption:@"Metal source"];
    self.source = [self codeView:self.start[@"msl"] ?: @"// fragment metal source\n"];
    [self caption:@"Manifest (JSON)"];
    self.manifest = [self codeView:self.start[@"manifest"] ? [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:self.start[@"manifest"] options:NSJSONWritingPrettyPrinted error:NULL] encoding:NSUTF8StringEncoding] : @"{\n  \"name\": \"My effect\"\n}"];
    self.compileButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.compileButton setTitle:@"Compile" forState:UIControlStateNormal];
    [self.compileButton addTarget:self action:@selector(compileTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.compileButton];
    self.problem = [self caption:@""];
    self.problem.textColor = SGRSecondary();
    self.problem.numberOfLines = 0;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width, top = self.view.safeAreaInsets.top + 8;
    for (UIView *view in self.view.subviews) {
        if ([view isKindOfClass:UILabel.class]) continue;
    }
    // The labels are laid out by their order in the subviews: source caption, source, manifest caption, manifest.
    CGFloat y = top;
    CGFloat field = MIN(160, (self.view.bounds.size.height - top) / 3);
    for (UIView *view in self.view.subviews) {
        if ([view isKindOfClass:UILabel.class]) {
            view.frame = CGRectMake(16, y, width - 32, 16);
            y += 20;
        } else if (view == self.compileButton) {
            view.frame = CGRectMake(16, y + 8, width - 32, 36);
            y += 52;
        } else if (view == self.problem) {
            view.frame = CGRectMake(16, y, width - 32, 40);
            y += 44;
        } else if ([view isKindOfClass:UITextView.class]) {
            view.frame = CGRectMake(16, y, width - 32, field);
            y += field + 8;
        }
    }
}

- (void)paste {
    self.source.text = UIPasteboard.generalPasteboard.string ?: self.source.text;
}

- (void)showProblem:(NSString *)problem { self.problem.text = problem; }
- (void)setBusy:(BOOL)busy { _busy = busy; self.compileButton.enabled = !busy; }

- (void)compile { [self compileTapped]; }

- (void)compileTapped {
    if (self.busy) return;
    [self setBusy:YES];
    NSString *source = self.source.text;
    NSData *data = [self.manifest.text dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *manifest = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (!source.length) {
        [self setBusy:NO];
        [self showProblem:@"The source is empty."];
        return;
    }
    if (![manifest isKindOfClass:NSDictionary.class]) {
        [self setBusy:NO];
        [self showProblem:@"The manifest is not JSON."];
        return;
    }
    // Compiler hook: Chroma compiles the Metal source into a pipeline here. Spour has no shader
    // compiler on this path, so the preset keeps the source and manifest as written.
    NSDictionary *preset = @{@"msl": source, @"manifest": manifest, @"own": @YES};
    [self setBusy:NO];
    if (self.compiled) self.compiled(preset);
    [self close];
}

- (void)close { [self.navigationController popViewControllerAnimated:YES]; }

@end

#pragma mark - SGRLogoRulesSheet

@interface SGRLogoRulesSheet ()
@property (nonatomic, copy) NSArray<NSString *> *points;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, copy) void (^answer)(BOOL);
@property (nonatomic, strong) UILabel *note;
@end

@implementation SGRLogoRulesSheet

- (instancetype)initWithPoints:(NSArray<NSString *> *)points url:(NSURL *)url answer:(void (^)(BOOL))answer {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _points = [points copy];
        _url = url;
        _answer = [answer copy];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.title = @"Before you share";
    UIScrollView *scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:scroll];
    UIStackView *column = [[UIStackView alloc] initWithFrame:CGRectMake(16, self.view.safeAreaInsets.top + 16, self.view.bounds.size.width - 32, 0)];
    column.axis = UILayoutConstraintAxisVertical;
    column.spacing = 12;
    for (NSString *point in self.points) {
        UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
        label.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightRegular, UIContentSizeCategoryAccessibilityLarge);
        label.textColor = SGRPrimary();
        label.numberOfLines = 0;
        label.text = [NSString stringWithFormat:@"• %@", point];
        [column addArrangedSubview:label];
    }
    if (self.url) {
        UIButton *link = [UIButton buttonWithType:UIButtonTypeSystem];
        [link setTitle:self.url.absoluteString forState:UIControlStateNormal];
        [link addTarget:self action:@selector(openRules) forControlEvents:UIControlEventTouchUpInside];
        [column addArrangedSubview:link];
    }
    UIButton *accept = [UIButton buttonWithType:UIButtonTypeSystem];
    [accept setTitle:@"I agree" forState:UIControlStateNormal];
    [accept addTarget:self action:@selector(accept) forControlEvents:UIControlEventTouchUpInside];
    [column addArrangedSubview:accept];
    UIButton *decline = [UIButton buttonWithType:UIButtonTypeSystem];
    [decline setTitle:@"Not now" forState:UIControlStateNormal];
    [decline addTarget:self action:@selector(decline) forControlEvents:UIControlEventTouchUpInside];
    [column addArrangedSubview:decline];
    [scroll addSubview:column];
    [column layoutIfNeeded];
    scroll.contentSize = CGSizeMake(scroll.bounds.size.width, CGRectGetMaxY(column.frame) + 32);
}

- (void)openRules { if (self.url) [[UIApplication sharedApplication] openURL:self.url options:@{} completionHandler:nil]; }
- (void)accept { [self answer:YES]; }
- (void)decline { [self answer:NO]; }

- (void)answer:(BOOL)accepted {
    if (self.answer) self.answer(accepted);
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)viewDidDisappear:(BOOL)animated {
    [super viewDidDisappear:animated];
    if (self.presentingViewController && !self.isBeingDismissed) [self dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - SGRLogoSheet

@interface SGRLogoSheet () <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *spotifyID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *current;
@property (nonatomic, strong) NSURL *apple;
@property (nonatomic, strong) UIImage *backdrop;
@property (nonatomic) BOOL appleDark;
@property (nonatomic) BOOL embedded;
@property (nonatomic) BOOL plain;
@property (nonatomic, copy) void (^picked)(SGLogo *);
@property (nonatomic, copy) void (^hide)(void);
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *column;
@property (nonatomic, strong) NSMutableArray<SGRLogoCard *> *cards;
@property (nonatomic, strong) SGLogoList *list;
@property (nonatomic) BOOL waiting;
@property (nonatomic) BOOL failed;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@end

@implementation SGRLogoSheet

- (instancetype)initWithKind:(NSString *)kind spotifyID:(NSString *)spotifyID name:(NSString *)name apple:(NSURL *)apple appleDark:(BOOL)appleDark current:(NSString *)current picked:(void (^)(SGLogo *))picked {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _kind = [kind copy];
        _spotifyID = [spotifyID copy];
        _name = [name copy];
        _apple = apple;
        _appleDark = appleDark;
        _current = [current copy];
        _picked = [picked copy];
        _cards = [NSMutableArray array];
    }
    return self;
}

- (instancetype)initPresentedWithKind:(NSString *)kind spotifyID:(NSString *)spotifyID name:(NSString *)name apple:(NSURL *)apple appleDark:(BOOL)appleDark current:(NSString *)current picked:(void (^)(SGLogo *))picked {
    return [self initWithKind:kind spotifyID:spotifyID name:name apple:apple appleDark:appleDark current:current picked:picked];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.title = self.name.length ? [NSString stringWithFormat:@"Logo of %@", self.name] : @"Logo";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];
    self.scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scroll];
    self.column = [[UIStackView alloc] initWithFrame:CGRectZero];
    self.column.axis = UILayoutConstraintAxisVertical;
    self.column.spacing = 12;
    [self.scroll addSubview:self.column];
    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = [UIColor whiteColor];
    [self.view addSubview:self.spinner];
    [self.spinner startAnimating];
    [self loadContent];
    [self loadEmbedded];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    self.spinner.center = CGPointMake(self.view.bounds.size.width / 2, self.view.safeAreaInsets.top + 60);
    self.column.frame = CGRectMake(16, self.view.safeAreaInsets.top + 12, self.view.bounds.size.width - 32, 0);
    [self.column layoutIfNeeded];
    self.scroll.contentSize = CGSizeMake(self.scroll.bounds.size.width, CGRectGetMaxY(self.column.frame) + 32);
}

- (UILabel *)label:(UIColor *)color text:(NSString *)text {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.text = text;
    label.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge);
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

- (void)loadContent {
    // The local half of the logo pipeline. A service's SGLogoList would be fetched for the item here.
    SGLogoList *list = [SGLogoList new];
    NSMutableArray *logos = [NSMutableArray array];
    for (NSURL *file in SGRLogoFiles()) {
        UIImage *image = [UIImage imageWithContentsOfFile:file.path];
        if (!image) continue;
        SGLogo *logo = [SGLogo new];
        logo.identifier = file.lastPathComponent.stringByDeletingPathExtension;
        logo.url = file;
        logo.size = image.size;
        logo.own = YES;
        logo.author = @"You";
        [logos addObject:logo];
    }
    list.logos = logos;
    list.chosen = self.current;
    self.list = list;
    self.waiting = NO;
    [self.spinner stopAnimating];
    [self build:list waiting:NO failed:NO];
}

- (void)loadEmbedded {
    if (!self.embedded) return;
    [self build:self.list waiting:NO failed:NO];
}

- (void)build:(SGLogoList *)list waiting:(BOOL)waiting failed:(BOOL)failed {
    for (UIView *view in self.column.arrangedSubviews) {
        [self.column removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    [self.cards removeAllObjects];
    self.waiting = waiting;
    self.failed = failed;
    if (waiting) [self.spinner startAnimating];
    if (failed) [self.column addArrangedSubview:[self label:SGRSecondary() text:@"Logos could not be loaded."]];
    for (SGLogo *logo in list.logos) {
        SGRLogoCard *card = [self cardFor:logo light:NO];
        [self.column addArrangedSubview:card];
        [self.cards addObject:card];
    }
    [self.column addArrangedSubview:[self addRow]];
    [self.view setNeedsLayout];
}

- (SGRLogoCard *)cardFor:(SGLogo *)logo light:(BOOL)light {
    SGRLogoCard *card = [SGRLogoCard new];
    card.logo = logo;
    card.pick = logo.identifier;
    card.frame = CGRectMake(0, 0, self.view.bounds.size.width - 32, 88);
    [card addTarget:self action:@selector(chose:) forControlEvents:UIControlEventTouchUpInside];
    [card setChosen:[logo.identifier isEqualToString:self.current]];
    return card;
}

- (UIControl *)addRow {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"Add a logo of your own" forState:UIControlStateNormal];
    [button setImage:[UIImage systemImageNamed:@"plus"] forState:UIControlStateNormal];
    button.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
    button.layer.cornerRadius = SGRRadiusCard;
    button.frame = CGRectMake(0, 0, self.view.bounds.size.width - 32, 52);
    [button addTarget:self action:@selector(addOwn) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)addOwn { [self choosePhoto]; }

- (void)addOwnLogo:(SGLogo *)logo number:(NSUInteger)number of:(NSUInteger)of {
    [self add:logo caption:[NSString stringWithFormat:@"%@ (%lu of %lu)", logo.author ?: @"Logo", (unsigned long)number, (unsigned long)of] link:nil];
}

- (void)add:(SGLogo *)logo caption:(NSString *)caption link:(NSURL *)link {
    if (!logo) return;
    SGRLogoCard *card = [self cardFor:logo light:NO];
    [self.column insertArrangedSubview:card atIndex:0];
    [self.cards insertObject:card atIndex:0];
    [self.view setNeedsLayout];
}

- (void)addHidden {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"Hide the logo" forState:UIControlStateNormal];
    [button addTarget:self action:@selector(hideLogo) forControlEvents:UIControlEventTouchUpInside];
    [self.column addArrangedSubview:button];
}

- (void)hideLogo { if (self.hide) self.hide(); [self close]; }

- (void)shareOwn:(SGLogo *)logo {
    // Server hook: a shared logo would go through SGRSetLookServiceHandler() (SGRLookKit.h) here.
    [self alert:@"Sharing" message:@"Logos stay on this phone in this build."];
}

- (UIButton *)smallButton:(NSString *)title action:(void (^)(void))action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    [button addAction:[UIAction actionWithHandler:^(__kindof UIAction *sender) { if (action) action(); }] forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)rebuild { [self build:self.list waiting:self.waiting failed:self.failed]; }

- (void)alert:(NSString *)title message:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)chooseSource { [self choosePhoto]; }

- (void)choosePhoto {
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.mediaTypes = @[@"public.image"];
    picker.delegate = self;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey,id> *)info {
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:^{
        if (!image) return;
        NSString *identifier = NSUUID.UUID.UUIDString;
        NSURL *file = [SGRLogoStore() URLByAppendingPathComponent:[identifier stringByAppendingPathExtension:@"png"]];
        [UIImagePNGRepresentation(image) writeToURL:file atomically:YES];
        [self loadContent];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

- (void)chooseFile { [self choosePhoto]; }
- (void)receivedFile:(NSURL *)file from:(NSString *)from { [self keep:file logo:nil]; }

- (void)keep:(NSURL *)file logo:(SGLogo *)logo {
    if (file) {
        NSURL *destination = [SGRLogoStore() URLByAppendingPathComponent:file.lastPathComponent];
        [NSFileManager.defaultManager copyItemAtURL:file toURL:destination error:NULL];
    }
    [self loadContent];
}

- (void)editOwn:(SGLogo *)logo { [self choosePhoto]; }

- (void)confirmRemove:(SGLogo *)logo {
    if (!logo.url.isFileURL) return;
    [NSFileManager.defaultManager removeItemAtURL:logo.url error:NULL];
    [self loadContent];
}

- (void)removeOwn:(SGLogo *)logo { [self confirmRemove:logo]; }

- (void)report:(SGLogo *)logo reason:(NSString *)reason {
    [self alert:@"Reported" message:@"Thank you. Nothing leaves this phone in this build."];
}

- (void)markChosen {
    for (SGRLogoCard *card in self.cards) [card setChosen:[card.pick isEqualToString:self.current]];
}

- (void)chose:(SGRLogoCard *)card {
    SGLogo *logo = card.logo;
    if (!logo) return;
    self.current = logo.identifier;
    [self markChosen];
    if (self.picked) self.picked(logo);
    [self close];
}

- (void)close { [self dismissViewControllerAnimated:YES completion:nil]; }

@end
