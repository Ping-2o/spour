#import "Core/SGCore.h"
#import "SGRArtworkKit.h"
#import "SGRCoverKit.h"
#import "SGRTokens.h"

#pragma mark - keys

BOOL SGRCoverOwnEnabled(void) { return SGFlag(SGRKeyCoverOwn, NO); }
BOOL SGRCoverOwnSharesEnabled(void) { return SGFlag(SGRKeyCoverOwnShares, NO); }

#pragma mark - small helpers

static NSURL *SGRCoverStore(void) {
    return SGRSharedArtworkCache().folder;
}

static NSString *SGRHexFromColor(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat white = 0;
        if (![color getWhite:&white alpha:&a]) return nil;
        r = g = b = white;
    }
    return [NSString stringWithFormat:@"%02X%02X%02X", (int)lround(r * 255), (int)lround(g * 255), (int)lround(b * 255)];
}

static CGFloat SGRLuminance(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) {
        CGFloat white = 0;
        if (![color getWhite:&white alpha:&a]) return 0;
        r = g = b = white;
    }
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
}

static UIColor *SGRDominantColor(UIImage *image) {
    CGImageRef cg = image.CGImage;
    if (!cg) return [UIColor darkGrayColor];
    enum { side = 16 };
    unsigned char pixels[side * side * 4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixels, side, side, 8, side * 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!context) return [UIColor darkGrayColor];
    CGContextDrawImage(context, CGRectMake(0, 0, side, side), cg);
    CGContextRelease(context);
    double r = 0, g = 0, b = 0;
    for (size_t i = 0; i < side * side; i++) {
        r += pixels[i * 4]; g += pixels[i * 4 + 1]; b += pixels[i * 4 + 2];
    }
    double count = side * side;
    return [UIColor colorWithRed:r / count / 255.0 green:g / count / 255.0 blue:b / count / 255.0 alpha:1];
}

static UIImage *SGRCropImage(UIImage *image, CGRect unit, CGSize output) {
    CGImageRef cg = image.CGImage;
    if (!cg) return image;
    CGFloat width = CGImageGetWidth(cg), height = CGImageGetHeight(cg);
    CGRect rect = CGRectIntersection(CGRectMake(unit.origin.x * width, unit.origin.y * height,
                                               unit.size.width * width, unit.size.height * height),
                                    CGRectMake(0, 0, width, height));
    if (CGRectIsEmpty(rect)) rect = CGRectMake(0, 0, width, height);
    CGImageRef cropped = CGImageCreateWithImageInRect(cg, rect);
    if (!cropped) return image;
    if (output.width < 1 || output.height < 1) output = CGSizeMake(rect.size.width, rect.size.height);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:output];
    UIImage *result = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [[UIImage imageWithCGImage:cropped] drawInRect:CGRectMake(0, 0, output.width, output.height)];
    }];
    CGImageRelease(cropped);
    return result;
}

static NSArray<UIColor *> *SGRTextColorsFor(UIColor *color) {
    return SGRLuminance(color) > 0.55
        ? @[[UIColor blackColor], [UIColor colorWithWhite:0 alpha:0.7], [UIColor colorWithWhite:0 alpha:0.45]]
        : @[[UIColor whiteColor], [UIColor colorWithWhite:1 alpha:0.7], [UIColor colorWithWhite:1 alpha:0.45]];
}

static NSString *SGRString(id value) { return [value isKindOfClass:NSString.class] ? value : nil; }
static NSInteger SGRInteger(id value) { return [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0; }
static BOOL SGRBool(id value) { return [value respondsToSelector:@selector(boolValue)] ? [value boolValue] : NO; }

#pragma mark - SGCoverMedia

@interface SGCoverMedia ()
+ (instancetype)mediaFromJSON:(NSDictionary *)json;
@end

@implementation SGCoverMedia

+ (instancetype)mediaFromJSON:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGCoverMedia *media = [SGCoverMedia new];
    media.identifier = SGRString(json[@"id"]) ?: SGRString(json[@"identifier"]);
    media.kind = SGRString(json[@"kind"]);
    media.spotifyID = SGRString(json[@"spotifyID"]) ?: SGRString(json[@"spotify_id"]);
    media.slot = SGRString(json[@"slot"]);
    media.name = SGRString(json[@"name"]);
    media.artist = SGRString(json[@"artist"]);
    media.reason = SGRString(json[@"reason"]);
    media.color = SGRString(json[@"color"]);
    media.state = SGRInteger(json[@"state"]);
    media.still = SGRBool(json[@"still"]);
    media.own = SGRBool(json[@"own"]);
    media.removalRequested = SGRBool(json[@"removalRequested"]);
    media.removalDeclined = SGRBool(json[@"removalDeclined"]);
    NSString *url = SGRString(json[@"url"]);
    media.url = url.length ? [NSURL URLWithString:url] : nil;
    NSString *poster = SGRString(json[@"poster"]);
    media.poster = poster.length ? [NSURL URLWithString:poster] : nil;
    media.width = SGRInteger(json[@"width"]);
    media.height = SGRInteger(json[@"height"]);
    media.durationMs = SGRInteger(json[@"durationMs"]);
    media.bytes = SGRInteger(json[@"bytes"]);
    media.picks = SGRInteger(json[@"picks"]);
    return media;
}

+ (instancetype)fieldsFrom:(NSDictionary *)json { return [self mediaFromJSON:json]; }
+ (instancetype)uploadFrom:(NSDictionary *)json { return [self mediaFromJSON:json]; }
+ (instancetype)coverFrom:(NSDictionary *)json { return [self mediaFromJSON:json]; }

- (NSDictionary *)JSONObject {
    NSMutableDictionary *json = [NSMutableDictionary dictionary];
    void (^put)(NSString *, id) = ^(NSString *key, id value) { if (value) json[key] = value; };
    put(@"id", self.identifier);
    put(@"kind", self.kind);
    put(@"spotifyID", self.spotifyID);
    put(@"slot", self.slot);
    put(@"name", self.name);
    put(@"artist", self.artist);
    put(@"reason", self.reason);
    put(@"color", self.color);
    put(@"url", self.url.absoluteString);
    put(@"poster", self.poster.absoluteString);
    json[@"state"] = @(self.state);
    json[@"still"] = @(self.still);
    json[@"own"] = @(self.own);
    json[@"removalRequested"] = @(self.removalRequested);
    json[@"removalDeclined"] = @(self.removalDeclined);
    json[@"width"] = @(self.width);
    json[@"height"] = @(self.height);
    json[@"durationMs"] = @(self.durationMs);
    json[@"bytes"] = @(self.bytes);
    json[@"picks"] = @(self.picks);
    return json;
}

@end

#pragma mark - SGCoverListing

@implementation SGCoverListing

+ (instancetype)listingFrom:(NSDictionary *)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGCoverListing *listing = [SGCoverListing new];
    listing.community = SGRBool(json[@"community"]);
    listing.chosen = SGRString(json[@"chosen"]);
    NSMutableArray *covers = [NSMutableArray array];
    for (NSDictionary *entry in json[@"covers"]) {
        SGCoverMedia *media = [SGCoverMedia coverFrom:entry];
        if (media) [covers addObject:media];
    }
    listing.covers = covers;
    return listing;
}

- (SGCoverMedia *)coverWithID:(NSString *)identifier {
    for (SGCoverMedia *media in self.covers) if ([media.identifier isEqualToString:identifier]) return media;
    return nil;
}

- (SGCoverMedia *)firstVideoFor:(NSString *)spotifyID fallbacks:(NSArray<SGCoverMedia *> *)fallbacks {
    for (SGCoverMedia *media in self.covers) {
        if (!media.still && [media.spotifyID isEqualToString:spotifyID]) return media;
    }
    for (SGCoverMedia *media in self.covers) if (!media.still) return media;
    for (SGCoverMedia *media in fallbacks) if (!media.still) return media;
    return self.covers.firstObject ?: fallbacks.firstObject;
}

@end

#pragma mark - SGCoverSource / SGOwnCoverSource

@implementation SGCoverSource

+ (instancetype)sourceAt:(NSURL *)url refusal:(SGCoverRefusal *)refusal {
    if (refusal) *refusal = SGCoverRefusalNone;
    if (!url || ![NSFileManager.defaultManager fileExistsAtPath:url.path]) {
        if (refusal) *refusal = SGCoverRefusalMissing;
        return nil;
    }
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:NULL];
    if (!data.length) {
        if (refusal) *refusal = SGCoverRefusalUnreadable;
        return nil;
    }
    NSString *extension = url.pathExtension.lowercaseString;
    BOOL video = [@[@"mov", @"mp4", @"m4v"] containsObject:extension];
    BOOL image = [@[@"png", @"jpg", @"jpeg", @"heic", @"heif", @"webp", @"gif"] containsObject:extension];
    if (!video && !image) {
        if (refusal) *refusal = SGCoverRefusalUnsupported;
        return nil;
    }
    SGCoverSource *source = [SGCoverSource new];
    source.url = url;
    source.data = data;
    source.kind = video ? SGCoverMediaVideo : SGCoverMediaStill;
    if (video) {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:url options:nil];
        source.duration = CMTimeGetSeconds(asset.duration);
        CGSize size = CGSizeZero;
        for (AVAssetTrack *track in [asset tracksWithMediaType:AVMediaTypeVideo]) {
            size = track.naturalSize;
            break;
        }
        source.size = size;
    } else {
        UIImage *image = [UIImage imageWithData:data];
        if (!image) {
            if (refusal) *refusal = SGCoverRefusalUnreadable;
            return nil;
        }
        source.size = image.size;
    }
    return source;
}

@end

@implementation SGOwnCoverSource

+ (instancetype)sourceAt:(NSURL *)url refusal:(SGCoverRefusal *)refusal {
    SGCoverSource *read = [SGCoverSource sourceAt:url refusal:refusal];
    if (!read) return nil;
    SGOwnCoverSource *source = [SGOwnCoverSource new];
    source.file = read.url;
    source.media = read.kind;
    source.size = read.size;
    source.duration = read.duration;
    return source;
}

+ (instancetype)read:(NSURL *)url refusal:(SGCoverRefusal *)refusal {
    return [self sourceAt:url refusal:refusal];
}

@end

#pragma mark - SGCoverRound

@implementation SGCoverRound
@end

#pragma mark - SGCoverMosaicView

@interface SGCoverMosaicView ()
@property (nonatomic, strong) UIView *clip;
@property (nonatomic, strong) NSMutableArray<UIImageView *> *pictures;
@property (nonatomic, strong) UIImageView *disc;
@property (nonatomic) BOOL waiting;
@property (nonatomic) BOOL shadowed;
@end

@implementation SGCoverMosaicView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _pictures = [NSMutableArray array];
        _clip = [[UIView alloc] initWithFrame:self.bounds];
        _clip.clipsToBounds = YES;
        _clip.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_clip];
    }
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.clip.frame = self.bounds;
    CGSize size = self.bounds.size;
    NSUInteger count = self.pictures.count;
    for (NSUInteger index = 0; index < count; index++) {
        UIImageView *picture = self.pictures[index];
        CGFloat inset = 6 * index;
        picture.frame = CGRectInset(self.bounds, inset, inset);
        picture.layer.cornerRadius = MAX(0, MIN(size.width, size.height) / 8 - index);
        picture.layer.cornerCurve = kCACornerCurveContinuous;
    }
    if (self.disc) self.disc.frame = CGRectInset(self.bounds, size.width / 4, size.height / 4);
}

- (void)showShadow:(BOOL)on {
    self.shadowed = on;
    self.layer.shadowColor = UIColor.blackColor.CGColor;
    self.layer.shadowOpacity = on ? 0.35 : 0;
    self.layer.shadowRadius = 18;
    self.layer.shadowOffset = CGSizeMake(0, 8);
}

- (void)place:(UIImage *)image nearest:(BOOL)nearest duration:(NSTimeInterval)duration {
    if (!image) return;
    UIImageView *picture = [[UIImageView alloc] initWithImage:image];
    picture.contentMode = UIViewContentModeScaleAspectFill;
    picture.clipsToBounds = YES;
    picture.alpha = 0;
    [self.clip insertSubview:picture atIndex:0];
    [self.pictures insertObject:picture atIndex:0];
    while (self.pictures.count > 4) {
        UIImageView *old = self.pictures.lastObject;
        [old removeFromSuperview];
        [self.pictures removeLastObject];
    }
    [UIView animateWithDuration:duration animations:^{
        picture.alpha = 1;
        [self setNeedsLayout];
        [self layoutIfNeeded];
    }];
}

- (void)dropBelow:(UIView *)view {
    if (![self.pictures containsObject:(id)view]) return;
    [self.pictures removeObject:(id)view];
    [self.pictures addObject:(id)view];
    [self setNeedsLayout];
    [UIView animateWithDuration:0.25 animations:^{ [self layoutIfNeeded]; }];
}

- (void)showLevel:(NSArray<NSNumber *> *)levels duration:(NSTimeInterval)duration {
    [UIView animateWithDuration:duration animations:^{
        for (NSUInteger index = 0; index < self.pictures.count; index++) {
            CGFloat level = index < levels.count ? levels[index].doubleValue : 0;
            self.pictures[index].alpha = 0.25 + 0.75 * level;
            CGFloat scale = 1 - 0.06 * index;
            self.pictures[index].transform = CGAffineTransformMakeScale(scale, scale);
        }
    }];
}

- (void)showSharp:(UIImage *)image duration:(NSTimeInterval)duration {
    [self place:image nearest:YES duration:duration];
}

- (void)clearWithDuration:(NSTimeInterval)duration {
    NSArray *gone = [self.pictures copy];
    [self.pictures removeAllObjects];
    [UIView animateWithDuration:duration animations:^{
        for (UIImageView *picture in gone) picture.alpha = 0;
    } completion:^(BOOL finished) {
        for (UIImageView *picture in gone) [picture removeFromSuperview];
    }];
}

- (void)setWaiting:(BOOL)waiting { _waiting = waiting; }

@end

#pragma mark - SGRCoverItem

@implementation SGRCoverItem
@end

#pragma mark - SGRCoverLook

@implementation SGRCoverLook
- (BOOL)longDescent { return SGRLuminance(self.pageColor ?: self.source) < 0.08; }
@end

#pragma mark - SGRCoverSource

@implementation SGRCoverSource

+ (instancetype)sourceWithColor:(UIColor *)color {
    SGRCoverSource *source = [SGRCoverSource new];
    source.color = color ?: SGRNeutralField();
    source.textColors = SGRTextColorsFor(source.color);
    source.system = NO;
    return source;
}

+ (instancetype)sourceOfImage:(UIImage *)image {
    return [self sourceWithColor:image ? SGRDominantColor(image) : nil];
}

+ (instancetype)sourceWithCatalog:(UIColor *)color {
    SGRCoverSource *source = [self sourceWithColor:color];
    source.system = YES;
    return source;
}

@end

#pragma mark - SGRCoverScheme

@implementation SGRCoverScheme

- (instancetype)init {
    if ((self = [super init])) {
        _field = SGRNeutralField();
        _accent = SGRAccent();
        _accentOn = [UIColor blackColor];
        _accentText = _accent;
        _disc = [UIColor colorWithWhite:1 alpha:0.1];
        _discGlyph = [UIColor whiteColor];
        _ink = [UIColor whiteColor];
        _inkSecondary = [UIColor colorWithWhite:1 alpha:0.65];
        _inkTertiary = [UIColor colorWithWhite:1 alpha:0.4];
        _inkQuaternary = [UIColor colorWithWhite:1 alpha:0.25];
        _separator = [UIColor colorWithWhite:1 alpha:0.12];
    }
    return self;
}

- (BOOL)whiteInk { return SGRLuminance(self.ink) > 0.5; }

- (BOOL)playFill:(UIColor **)fill on:(UIColor **)on accentSwitch:(BOOL)accentSwitch {
    UIColor *chosen = accentSwitch ? self.accent : self.ink;
    if (fill) *fill = chosen;
    if (on) *on = accentSwitch ? self.accentOn : self.field;
    return accentSwitch ? self.accentPlay : self.schemePlay;
}

+ (instancetype)schemeForPageColor:(UIColor *)pageColor themePage:(NSInteger)themePage source:(SGRCoverSource *)source foot:(UIColor *)foot vivid:(BOOL)vivid fullBleed:(BOOL)fullBleed {
    return [self schemeForPageColor:pageColor themePage:themePage source:source ink:source.ink
                         textColors:source.textColors vivid:vivid hueShares:nil fullBleed:fullBleed];
}

+ (instancetype)schemeForPageColor:(UIColor *)pageColor themePage:(NSInteger)themePage source:(SGRCoverSource *)source ink:(NSInteger)ink textColors:(NSArray<UIColor *> *)textColors vivid:(BOOL)vivid hueShares:(NSArray<NSNumber *> *)hueShares fullBleed:(BOOL)fullBleed {
    SGRCoverScheme *scheme = [SGRCoverScheme new];
    UIColor *base = source.color ?: pageColor ?: SGRNeutralField();
    scheme.field = base;
    scheme.light = SGRLuminance(base) > 0.55;
    UIColor *first = textColors.firstObject;
    if (first) {
        scheme.ink = first;
        scheme.inkSecondary = textColors.count > 1 ? textColors[1] : [first colorWithAlphaComponent:0.65];
        scheme.inkTertiary = textColors.count > 2 ? textColors[2] : [first colorWithAlphaComponent:0.4];
        scheme.inkQuaternary = [first colorWithAlphaComponent:0.25];
    }
    scheme.accentPlay = vivid;
    scheme.schemePlay = !vivid;
    return scheme;
}

+ (instancetype)schemeForOwnField:(UIColor *)field page:(UIColor *)page {
    SGRCoverScheme *scheme = [SGRCoverScheme new];
    if (field) scheme.field = field;
    if (page) {
        scheme.accent = page;
        scheme.accentText = page;
    }
    return scheme;
}

@end

#pragma mark - SGRCoverStandIn

@interface SGRCoverStandIn ()
@property (nonatomic, strong) UIImageView *view;
@end

@implementation SGRCoverStandIn

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        self.layer.cornerRadius = SGRRadiusThumb;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;
        _view = [[UIImageView alloc] initWithFrame:self.bounds];
        _view.contentMode = UIViewContentModeScaleAspectFill;
        _view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        [self addSubview:_view];
    }
    return self;
}

- (void)setPicture:(UIImage *)picture {
    _picture = picture;
    self.view.image = picture;
}

// In a window, a stand-in follows the now playing artwork until it is given one of its own.
- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [SGRCoverStandInWatcher watcherForStandIn:self];
}

@end

#pragma mark - SGRCoverEditor

@interface SGRCoverEditor () <UIScrollViewDelegate>
@property (nonatomic, strong) SGOwnCoverSource *source;
@property (nonatomic, copy) NSString *slot;
@property (nonatomic, copy) void (^done)(SGCoverMedia *);
@property (nonatomic, strong) UIImageView *pictureView;
@property (nonatomic, strong) UISegmentedControl *shape;
@property (nonatomic, strong) UISlider *start;
@property (nonatomic, strong) UISlider *length;
@property (nonatomic, strong) UILabel *startLabel;
@property (nonatomic, strong) UILabel *lengthLabel;
@property (nonatomic, strong) UIActivityIndicatorView *spinner;
@property (nonatomic, strong) UIImage *still;
@property (nonatomic) BOOL placed;
@property (nonatomic) BOOL working;
@end

@implementation SGRCoverEditor

- (instancetype)initWithSource:(SGOwnCoverSource *)source slot:(NSString *)slot done:(void (^)(SGCoverMedia *))done {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _source = source;
        _slot = [slot copy] ?: @"cover";
        _done = [done copy];
    }
    return self;
}

- (BOOL)moving { return self.source.media == SGCoverMediaVideo; }
- (NSString *)label { return self.slot.capitalizedString ?: @"Cover"; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.title = self.label;

    self.pictureView = [[UIImageView alloc] initWithFrame:CGRectZero];
    self.pictureView.contentMode = UIViewContentModeScaleAspectFit;
    self.pictureView.clipsToBounds = YES;
    [self.view addSubview:self.pictureView];

    self.shape = [[UISegmentedControl alloc] initWithItems:@[@"Square", @"Round"]];
    self.shape.selectedSegmentIndex = 0;
    [self.shape addTarget:self action:@selector(shapeChanged) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.shape];

    self.spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    self.spinner.color = [UIColor whiteColor];
    [self.view addSubview:self.spinner];
    [self.spinner startAnimating];

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemCancel target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Use" style:UIBarButtonItemStyleDone target:self action:@selector(use)];

    if (self.moving) {
        self.start = [[UISlider alloc] initWithFrame:CGRectZero];
        self.length = [[UISlider alloc] initWithFrame:CGRectZero];
        self.startLabel = [self labelView];
        self.lengthLabel = [self labelView];
        [self.start addTarget:self action:@selector(slid) forControlEvents:UIControlEventValueChanged];
        [self.length addTarget:self action:@selector(slid) forControlEvents:UIControlEventValueChanged];
        [self.view addSubview:self.start];
        [self.view addSubview:self.length];
    }
    [self makeStill];
}

- (UILabel *)labelView {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightMedium, UIContentSizeCategoryAccessibilityMedium);
    label.textColor = SGRSecondary();
    [self.view addSubview:label];
    return label;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width, height = self.view.bounds.size.height;
    CGFloat top = self.view.safeAreaInsets.top + 8, bottom = self.view.safeAreaInsets.bottom;
    CGFloat controls = self.moving ? 150 : 90;
    self.pictureView.frame = CGRectMake(16, top, width - 32, MAX(80, height - top - bottom - controls));
    self.spinner.center = self.pictureView.center;
    self.shape.frame = CGRectMake(16, CGRectGetMaxY(self.pictureView.frame) + 8, width - 32, 32);
    if (self.moving) {
        self.startLabel.frame = CGRectMake(16, CGRectGetMaxY(self.shape.frame) + 8, width - 32, 16);
        self.start.frame = CGRectMake(16, CGRectGetMaxY(self.startLabel.frame), width - 32, 28);
        self.lengthLabel.frame = CGRectMake(16, CGRectGetMaxY(self.start.frame) + 4, width - 32, 16);
        self.length.frame = CGRectMake(16, CGRectGetMaxY(self.lengthLabel.frame), width - 32, 28);
    }
}

- (void)makeStill {
    if (self.moving) {
        AVURLAsset *asset = [AVURLAsset URLAssetWithURL:self.source.file options:nil];
        AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
        generator.appliesPreferredTrackTransform = YES;
        generator.maximumSize = CGSizeMake(1600, 1600);
        NSError *error = nil;
        CMTime time = CMTimeMakeWithSeconds(0, 600);
        CGImageRef image = [generator copyCGImageAtTime:time actualTime:NULL error:&error];
        if (image) {
            self.still = [UIImage imageWithCGImage:image];
            CGImageRelease(image);
        }
    } else {
        self.still = [UIImage imageWithContentsOfFile:self.source.file.path];
    }
    self.pictureView.image = self.still;
    [self.spinner stopAnimating];
    self.placed = self.still != nil;
    self.start.value = 0;
    self.length.value = 1;
    [self slid];
}

- (void)shapeChanged { [self.view setNeedsLayout]; }

- (void)slid {
    self.startLabel.text = [NSString stringWithFormat:@"Start %.1fs", self.start.value * self.source.duration];
    self.lengthLabel.text = [NSString stringWithFormat:@"Length %.1fs", MAX(0.5, self.length.value * self.source.duration)];
}

// The part of the picture the round or square cover takes, as a unit rect.
- (CGRect)crop {
    if (self.shape.selectedSegmentIndex == 1) return CGRectMake(0.1, 0.1, 0.8, 0.8);
    return CGRectMake(0, 0, 1, 1);
}

- (void)cancel {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

- (void)use {
    if (!self.still || self.working) return;
    self.working = YES;
    CGSize output = self.shape.selectedSegmentIndex == 1 ? CGSizeMake(640, 640) : CGSizeMake(640, 640 * self.still.size.height / MAX(1, self.still.size.width));
    UIImage *cropped = SGRCropImage(self.still, [self crop], output);
    NSString *identifier = NSUUID.UUID.UUIDString;
    NSURL *file = [SGRCoverStore() URLByAppendingPathComponent:[identifier stringByAppendingPathExtension:@"png"]];
    NSData *png = UIImagePNGRepresentation(cropped);
    [png writeToURL:file atomically:YES];
    [SGRSharedArtworkCache() noteFile:file.lastPathComponent bytes:png.length];

    SGCoverMedia *media = [SGCoverMedia new];
    media.identifier = identifier;
    media.kind = self.slot;
    media.slot = self.slot;
    media.name = self.label;
    media.still = YES;
    media.own = YES;
    media.url = file;
    media.width = (NSInteger)lround(output.width);
    media.height = (NSInteger)lround(output.height);
    media.bytes = (NSInteger)png.length;
    media.color = SGRHexFromColor(SGRDominantColor(cropped));

    // Server hook: Chroma uploads the cropped cover to chroma.pw here, and the answer's media takes
    // the place of the local one. Spour has no backend, so the file above is the cover.
    void (^done)(SGCoverMedia *) = self.done;
    [self.navigationController dismissViewControllerAnimated:YES completion:^{
        if (done) done(media);
    }];
}

@end

#pragma mark - SGRCoverSheet

@interface SGRCoverSheet ()
@property (nonatomic, strong) SGRCoverItem *item;
@property (nonatomic, copy) void (^picked)(SGCoverMedia *);
@property (nonatomic, copy) void (^chosen)(SGCoverMedia *);
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) UIStackView *column;
@property (nonatomic, strong) NSMutableArray<SGCoverMedia *> *covers;
@end

@implementation SGRCoverSheet

- (instancetype)initWithItem:(SGRCoverItem *)item picked:(void (^)(SGCoverMedia *))picked {
    return [self initWithItem:item picked:picked chosen:nil trail:nil embedded:NO];
}

- (instancetype)initWithItem:(SGRCoverItem *)item picked:(void (^)(SGCoverMedia *))picked chosen:(void (^)(SGCoverMedia *))chosen trail:(NSString *)trail embedded:(BOOL)embedded {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _item = item;
        _picked = [picked copy];
        _chosen = [chosen copy];
        _covers = [NSMutableArray array];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];
    self.title = self.item.title.length ? [NSString stringWithFormat:@"Cover of %@", self.item.title] : @"Cover";
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemClose target:self action:@selector(close)];

    self.scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    self.scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.view addSubview:self.scroll];
    self.column = [[UIStackView alloc] initWithFrame:CGRectZero];
    self.column.axis = UILayoutConstraintAxisVertical;
    self.column.spacing = 12;
    [self.scroll addSubview:self.column];

    [self readLocalCovers];
    [self build];
}

- (void)readLocalCovers {
    // The local listing: every cover file kept on the phone, newest first. A service's listing
    // (SGCoverListing) would be fetched for the item here where one exists.
    NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:SGRCoverStore()
                                                         includingPropertiesForKeys:@[NSURLContentModificationDateKey]
                                                                            options:NSDirectoryEnumerationSkipsHiddenFiles error:NULL];
    files = [files sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        NSDate *da = nil, *db = nil;
        [a getResourceValue:&da forKey:NSURLContentModificationDateKey error:NULL];
        [b getResourceValue:&db forKey:NSURLContentModificationDateKey error:NULL];
        return [(db ?: NSDate.distantPast) compare:(da ?: NSDate.distantPast)];
    }];
    for (NSURL *file in files) {
        UIImage *image = [UIImage imageWithContentsOfFile:file.path];
        if (!image) continue;
        SGCoverMedia *media = [SGCoverMedia new];
        media.identifier = file.lastPathComponent.stringByDeletingPathExtension;
        media.kind = self.item.kind;
        media.slot = self.item.kind;
        media.name = self.item.title;
        media.artist = self.item.artist;
        media.spotifyID = self.item.spotifyID;
        media.url = file;
        media.still = YES;
        media.own = YES;
        media.width = (NSInteger)image.size.width;
        media.height = (NSInteger)image.size.height;
        [self.covers addObject:media];
    }
}

- (void)build {
    for (UIView *view in self.column.arrangedSubviews) {
        [self.column removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    [self.column addArrangedSubview:[self addTile]];
    for (SGCoverMedia *media in self.covers) [self.column addArrangedSubview:[self tileFor:media]];
    CGSize size = self.view.bounds.size;
    self.column.frame = CGRectMake(16, 16, size.width - 32, 0);
    [self.column layoutIfNeeded];
    self.scroll.contentSize = CGSizeMake(size.width, CGRectGetMaxY(self.column.frame) + 32);
}

- (UIControl *)addTile {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:@"Add a cover of your own" forState:UIControlStateNormal];
    [button setImage:[UIImage systemImageNamed:@"plus"] forState:UIControlStateNormal];
    button.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
    button.layer.cornerRadius = SGRRadiusCard;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.frame = CGRectMake(0, 0, self.column.bounds.size.width, 56);
    button.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [button addTarget:self action:@selector(addOwn) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (UIControl *)tileFor:(SGCoverMedia *)media {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.frame = CGRectMake(0, 0, self.column.bounds.size.width, 88);
    button.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    button.layer.cornerRadius = SGRRadiusCard;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.clipsToBounds = YES;
    UIImageView *picture = [[UIImageView alloc] initWithFrame:CGRectMake(8, 8, 72, 72)];
    picture.contentMode = UIViewContentModeScaleAspectFill;
    picture.clipsToBounds = YES;
    picture.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    picture.layer.cornerRadius = SGRRadiusThumb;
    picture.userInteractionEnabled = NO;
    [button addSubview:picture];
    SGRLoadArtwork(media.url, ^(UIImage *image, NSError *error) { picture.image = image; });
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectMake(92, 8, button.bounds.size.width - 108, 72)];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    label.numberOfLines = 2;
    label.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryAccessibilityMedium);
    label.textColor = [UIColor whiteColor];
    label.text = media.own ? @"Your cover" : (media.name ?: @"Cover");
    label.userInteractionEnabled = NO;
    [button addSubview:label];
    objc_setAssociatedObject(button, "cover", media, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [button addTarget:self action:@selector(pick:) forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)addOwn {
    SGROwnCoverAdd(self, self.item.kind ?: @"cover", ^(SGCoverMedia *media) {
        if (!media) return;
        [self.covers insertObject:media atIndex:0];
        [self build];
    });
}

- (void)pick:(UIControl *)sender {
    SGCoverMedia *media = objc_getAssociatedObject(sender, "cover");
    if (!media) return;
    if (self.picked) self.picked(media);
    if (self.chosen) self.chosen(media);
    [self close];
}

- (void)close {
    [self.navigationController dismissViewControllerAnimated:YES completion:nil];
}

@end

#pragma mark - SGROwnCoverAdd

@interface SGRCoverPicker : NSObject <UIImagePickerControllerDelegate, UINavigationControllerDelegate>
@property (nonatomic, weak) UIViewController *host;
@property (nonatomic, copy) NSString *slot;
@property (nonatomic, copy) void (^done)(SGCoverMedia *);
@end

@implementation SGRCoverPicker

- (void)start {
    UIImagePickerController *picker = [[UIImagePickerController alloc] init];
    picker.sourceType = UIImagePickerControllerSourceTypePhotoLibrary;
    picker.mediaTypes = @[@"public.image", @"public.movie"];
    picker.delegate = self;
    [self.host presentViewController:picker animated:YES completion:nil];
}

- (void)imagePickerController:(UIImagePickerController *)picker didFinishPickingMediaWithInfo:(NSDictionary<UIImagePickerControllerInfoKey,id> *)info {
    NSURL *url = info[UIImagePickerControllerMediaURL];
    UIImage *image = info[UIImagePickerControllerOriginalImage];
    [picker dismissViewControllerAnimated:YES completion:^{
        UIView *hostView = self.host.view;
        if (!hostView) return;
        NSURL *file = url;
        if (!file && image) {
            NSString *name = [NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"png"];
            file = [NSTemporaryDirectory() stringByAppendingPathComponent:name].length ? [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]] : nil;
            [UIImagePNGRepresentation(image) writeToURL:file atomically:YES];
        }
        if (!file) return;
        SGCoverRefusal refusal = SGCoverRefusalNone;
        SGOwnCoverSource *source = [SGOwnCoverSource sourceAt:file refusal:&refusal];
        if (!source) return;
        SGRCoverEditor *editor = [[SGRCoverEditor alloc] initWithSource:source slot:self.slot done:self.done];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
        [self.host presentViewController:nav animated:YES completion:nil];
    }];
}

- (void)imagePickerControllerDidCancel:(UIImagePickerController *)picker {
    [picker dismissViewControllerAnimated:YES completion:nil];
}

@end

void SGROwnCoverAdd(UIViewController *host, NSString *slot, void (^done)(SGCoverMedia *)) {
    if (!host) return;
    SGRCoverPicker *picker = [SGRCoverPicker new];
    picker.host = host;
    picker.slot = slot;
    picker.done = done;
    objc_setAssociatedObject(host, "coverPicker", picker, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [picker start];
}
