#import <CoreText/CoreText.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "Core/SGCore.h"
#import "SGRFonts.h"
#import "SGRTokens.h"

NSNotificationName const SGRFontStoreChangedNotification = @"SGRFontStoreChangedNotification";

static NSString *const kSystemIdentifier = @"system";
static NSString *const kBuiltInPrefix = @"builtin:";
static NSString *const kFilePrefix = @"file:";

// The faces the store knows how to describe, in the order it shows them. Only the ones this iOS
// has are offered.
static NSArray<NSDictionary *> *knownFamilies(void) {
    return @[
        @{@"family": @"SF Pro Rounded", @"name": @"SF Rounded", @"kind": @(SGRFontKindSans), @"about": @"Apple's rounded sans, soft at the corners."},
        @{@"family": @"New York", @"name": @"New York", @"kind": @(SGRFontKindSerif), @"about": @"Apple's serif for reading."},
        @{@"family": @"SF Mono", @"name": @"SF Mono", @"kind": @(SGRFontKindMono), @"about": @"Apple's monospaced sans."},
        @{@"family": @"Avenir Next", @"name": @"Avenir Next", @"kind": @(SGRFontKindSans), @"about": @"A geometric humanist sans."},
        @{@"family": @"Helvetica Neue", @"name": @"Helvetica Neue", @"kind": @(SGRFontKindSans), @"about": @"The classic neutral sans."},
        @{@"family": @"Gill Sans", @"name": @"Gill Sans", @"kind": @(SGRFontKindDisplay), @"about": @"A humanist display sans."},
        @{@"family": @"American Typewriter", @"name": @"American Typewriter", @"kind": @(SGRFontKindDisplay), @"about": @"A warm slab serif with typewriter roots."},
        @{@"family": @"Spotify Mix UI", @"name": @"Spotify Mix UI", @"kind": @(SGRFontKindSans), @"about": @"Spotify's own sans."},
        @{@"family": @"Circular Sp", @"name": @"Circular Sp", @"kind": @(SGRFontKindSans), @"about": @"Spotify's older brand sans."},
    ];
}

// A family name's rough kind, for a file of the user's whose descriptor says little.
static SGRFontKind kindOfFont(UIFont *font) {
    if (!font) return SGRFontKindSans;
    UIFontDescriptorSymbolicTraits traits = font.fontDescriptor.symbolicTraits;
    if (traits & UIFontDescriptorTraitMonoSpace) return SGRFontKindMono;
    NSString *family = font.familyName.lowercaseString;
    NSArray<NSString *> *serif = @[@"new york", @"times", @"georgia", @"palatino", @"baskerville", @"didot", @"charter", @"iowan", @"serif", @"garamond", @"caslon"];
    NSArray<NSString *> *hand = @[@"snell", @"zapfino", @"bradley", @"chalk", @"marker", @"noteworthy", @"savoye", @"party", @"script", @"hand"];
    NSArray<NSString *> *display = @[@"gill", @"copperplate", @"papyrus", @"herculanum", @"optima", @"futura", @"impact", @"typewriter"];
    for (NSString *word in serif) if ([family containsString:word]) return SGRFontKindSerif;
    for (NSString *word in hand) if ([family containsString:word]) return SGRFontKindHandwriting;
    for (NSString *word in display) if ([family containsString:word]) return SGRFontKindDisplay;
    return SGRFontKindSans;
}

static NSString *kindName(SGRFontKind kind) {
    switch (kind) {
        case SGRFontKindSans: return @"Sans serif";
        case SGRFontKindSerif: return @"Serif";
        case SGRFontKindMono: return @"Monospaced";
        case SGRFontKindDisplay: return @"Display";
        case SGRFontKindHandwriting: return @"Handwriting";
        case SGRFontKindAll: break;
    }
    return @"All";
}

static NSURL *fontsFolder(void) {
    static NSURL *folder;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *documents = [NSFileManager.defaultManager URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
        folder = [documents URLByAppendingPathComponent:@"Fonts" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:NULL];
    });
    return folder;
}

// Registers every font file kept in the store; CoreText ignores one it has already taken.
static void registerStoredFonts(void) {
    NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:fontsFolder()
                                                          includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:NULL];
    for (NSURL *file in files) {
        NSString *extension = file.pathExtension.lowercaseString;
        if (![extension isEqualToString:@"ttf"] && ![extension isEqualToString:@"otf"] && ![extension isEqualToString:@"ttc"]) continue;
        CTFontManagerRegisterFontsForURL((__bridge CFURLRef)file, kCTFontManagerScopeProcess, NULL);
    }
}

#pragma mark - entry

@interface SGRFontEntry ()
@property (nonatomic, copy, readwrite) NSString *identifier;
@property (nonatomic, copy, readwrite) NSString *name;
@property (nonatomic, copy, readwrite) NSString *designer;
@property (nonatomic, copy, readwrite) NSString *about;
@property (nonatomic, copy, readwrite) NSString *family;
@property (nonatomic, readwrite) SGRFontKind kind;
@property (nonatomic, strong, readwrite) NSURL *fileURL;
@property (nonatomic, copy) NSString *postScriptName;
@end

@implementation SGRFontEntry

- (BOOL)isBuiltIn {
    return self.fileURL == nil;
}

- (BOOL)isInUse {
    NSString *chosen = [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyFont];
    if (!chosen.length) chosen = SGRDefaultFontIdentifier;   // the unset default, not written to disk
    return chosen.length && [chosen isEqualToString:self.identifier];
}

- (BOOL)isAvailable {
    return self.postScriptName.length && [UIFont fontWithName:self.postScriptName size:12] != nil;
}

- (UIFont *)fontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    if (!self.postScriptName.length) return nil;
    UIFont *font = [UIFont fontWithName:self.postScriptName size:size];
    if (!font) return nil;
    if (weight >= UIFontWeightSemibold && !(font.fontDescriptor.symbolicTraits & UIFontDescriptorTraitBold)) {
        UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithSymbolicTraits:font.fontDescriptor.symbolicTraits | UIFontDescriptorTraitBold];
        font = descriptor ? ([UIFont fontWithDescriptor:descriptor size:size] ?: font) : font;
    }
    return font;
}

@end

#pragma mark - store

@interface SGRFontStore ()
@property (nonatomic, copy, readwrite) NSArray<SGRFontEntry *> *builtIns;
@property (nonatomic, copy, readwrite) NSArray<SGRFontEntry *> *yours;
@property (nonatomic, strong, readwrite) SGRFontEntry *current;
@end

@implementation SGRFontStore

+ (SGRFontStore *)shared {
    static SGRFontStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        store = [SGRFontStore new];
    });
    return store;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    SGMigrateKey(SGRKeyFontWas, SGRKeyFont);
    registerStoredFonts();
    [self reload];
    return self;
}

- (void)reload {
    NSMutableArray<SGRFontEntry *> *builtIns = [NSMutableArray array];
    // The way back to Spotify's own font, since an unset key now means Helvetica Neue.
    SGRFontEntry *system = [SGRFontEntry new];
    system.identifier = kSystemIdentifier;
    system.name = @"Spotify's";
    system.designer = @"Spotify";
    system.about = @"Spotify's own font: the system's.";
    system.family = @"System";
    system.kind = SGRFontKindSans;
    [builtIns addObject:system];
    NSArray<NSString *> *families = [UIFont familyNames];
    for (NSDictionary *known in knownFamilies()) {
        NSString *family = known[@"family"];
        if (![families containsObject:family]) continue;
        UIFont *font = [UIFont fontWithName:family size:12]
            ?: [UIFont fontWithName:[UIFont fontNamesForFamilyName:family].firstObject size:12];
        if (!font) continue;
        SGRFontEntry *entry = [SGRFontEntry new];
        entry.identifier = [kBuiltInPrefix stringByAppendingString:family];
        entry.name = known[@"name"] ?: family;
        entry.designer = @"Apple";
        entry.about = known[@"about"];
        entry.family = family;
        entry.kind = [known[@"kind"] integerValue];
        entry.postScriptName = font.fontName;
        [builtIns addObject:entry];
    }

    NSMutableArray<SGRFontEntry *> *yours = [NSMutableArray array];
    NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:fontsFolder()
                                                          includingPropertiesForKeys:nil options:NSDirectoryEnumerationSkipsHiddenFiles error:NULL];
    for (NSURL *file in [files sortedArrayUsingComparator:^NSComparisonResult(NSURL *a, NSURL *b) {
        return [a.lastPathComponent localizedStandardCompare:b.lastPathComponent];
    }]) {
        NSString *extension = file.pathExtension.lowercaseString;
        if (![extension isEqualToString:@"ttf"] && ![extension isEqualToString:@"otf"] && ![extension isEqualToString:@"ttc"]) continue;
        NSArray *descriptors = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)file));
        CTFontDescriptorRef descriptor = (__bridge CTFontDescriptorRef)descriptors.firstObject;
        if (!descriptor) continue;
        CTFontRef font = CTFontCreateWithFontDescriptor(descriptor, 12, NULL);
        if (!font) continue;
        NSString *family = CFBridgingRelease(CTFontCopyFamilyName(font));
        NSString *full = CFBridgingRelease(CTFontCopyFullName(font));
        NSString *postScript = CFBridgingRelease(CTFontCopyPostScriptName(font));
        CFRelease(font);
        SGRFontEntry *entry = [SGRFontEntry new];
        entry.identifier = [kFilePrefix stringByAppendingString:file.lastPathComponent];
        entry.name = family.length ? family : file.lastPathComponent.stringByDeletingPathExtension;
        entry.designer = @"Imported";
        entry.about = full.length ? [NSString stringWithFormat:@"%@, from %@.", full, file.lastPathComponent] : file.lastPathComponent;
        entry.family = family ?: entry.name;
        entry.fileURL = file;
        entry.postScriptName = postScript;
        entry.kind = kindOfFont([UIFont fontWithName:postScript size:12]);
        [yours addObject:entry];
    }
    self.builtIns = builtIns;
    self.yours = yours;

    NSString *chosen = [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyFont];
    self.current = nil;
    for (SGRFontEntry *entry in [builtIns arrayByAddingObjectsFromArray:yours]) {
        if ([entry.identifier isEqualToString:chosen]) { self.current = entry; break; }
    }
    // Nothing stored: the out-of-box family, not written back, so a stored choice always wins.
    if (!self.current && !chosen.length) {
        for (SGRFontEntry *entry in builtIns) {
            if ([entry.identifier isEqualToString:SGRDefaultFontIdentifier]) { self.current = entry; break; }
        }
    }
}

- (NSArray<SGRFontEntry *> *)entriesOfKind:(SGRFontKind)kind {
    NSMutableArray<SGRFontEntry *> *entries = [NSMutableArray array];
    for (SGRFontEntry *entry in [self.builtIns arrayByAddingObjectsFromArray:self.yours]) {
        if (kind == SGRFontKindAll || entry.kind == kind) [entries addObject:entry];
    }
    return entries;
}

- (void)useEntry:(SGRFontEntry *)entry {
    if (entry) [NSUserDefaults.standardUserDefaults setObject:entry.identifier forKey:SGRKeyFont];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:SGRKeyFont];
    [self reload];
    [NSNotificationCenter.defaultCenter postNotificationName:SGRFontStoreChangedNotification object:self];
}

- (BOOL)importURLs:(NSArray<NSURL *> *)urls problem:(NSString *__autoreleasing *)problem {
    NSUInteger added = 0;
    [NSFileManager.defaultManager createDirectoryAtURL:fontsFolder() withIntermediateDirectories:YES attributes:nil error:NULL];
    for (NSURL *url in urls) {
        NSString *extension = url.pathExtension.lowercaseString;
        if (![extension isEqualToString:@"ttf"] && ![extension isEqualToString:@"otf"] && ![extension isEqualToString:@"ttc"]) { continue; }
        NSURL *copy = [fontsFolder() URLByAppendingPathComponent:url.lastPathComponent];
        [NSFileManager.defaultManager removeItemAtURL:copy error:NULL];
        NSError *error = nil;
        if (![NSFileManager.defaultManager copyItemAtURL:url toURL:copy error:&error]) { continue; }
        if (!CTFontManagerRegisterFontsForURL((__bridge CFURLRef)copy, kCTFontManagerScopeProcess, NULL)) {
            // Already registered under the same name is fine; nothing readable behind it is not.
            NSArray *descriptors = CFBridgingRelease(CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)copy));
            if (!descriptors.count) {
                [NSFileManager.defaultManager removeItemAtURL:copy error:NULL];
                continue;
            }
        }
        added++;
    }
    [self reload];
    if (added) [NSNotificationCenter.defaultCenter postNotificationName:SGRFontStoreChangedNotification object:self];
    if (!added) {
        if (problem) *problem = urls.count > 1 ? @"None of the files is a font iOS can read." : @"iOS could not read the font.";
        return NO;
    }
    return YES;
}

- (void)removeEntry:(SGRFontEntry *)entry {
    if (!entry.fileURL) return;
    CTFontManagerUnregisterFontsForURL((__bridge CFURLRef)entry.fileURL, kCTFontManagerScopeProcess, NULL);
    [NSFileManager.defaultManager removeItemAtURL:entry.fileURL error:NULL];
    if (entry.isInUse) [self useEntry:nil];
    else {
        [self reload];
        [NSNotificationCenter.defaultCenter postNotificationName:SGRFontStoreChangedNotification object:self];
    }
}

- (UIFont *)fontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    return [self.current fontOfSize:size weight:weight];
}

@end

#pragma mark - plate

@interface SGRFontPlate ()
@property (nonatomic) CGFloat radius;
@property (nonatomic, strong) CAGradientLayer *gradient;
@property (nonatomic, strong) UIVisualEffectView *glass;
@end

@implementation SGRFontPlate

- (instancetype)initWithRadius:(CGFloat)radius {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _radius = radius;
    self.layer.cornerRadius = radius;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.clipsToBounds = YES;
    _gradient = [CAGradientLayer layer];
    _gradient.colors = @[(id)[UIColor colorWithWhite:1 alpha:0.20].CGColor, (id)[UIColor colorWithWhite:1 alpha:0.06].CGColor];
    _gradient.startPoint = CGPointMake(0, 0);
    _gradient.endPoint = CGPointMake(1, 1);
    [self.layer addSublayer:_gradient];
    _glass = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
    _glass.userInteractionEnabled = NO;
    [self addSubview:_glass];
    _fill = [UIColor colorWithWhite:1 alpha:0.08];
    return self;
}

- (void)setFill:(UIColor *)fill {
    _fill = fill;
    [self setNeedsLayout];
}

- (void)setFlat:(BOOL)flat {
    _flat = flat;
    _glass.hidden = flat;
    self.gradient.hidden = flat;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.gradient.frame = self.bounds;
    self.glass.frame = self.bounds;
    self.layer.cornerRadius = _radius;
}

@end

#pragma mark - tile

@interface SGRFontTile ()
@property (nonatomic, strong) SGRFontPlate *plate;
@property (nonatomic, strong) UILabel *art;
@property (nonatomic, strong) UILabel *name;
@property (nonatomic, strong) UILabel *meta;
@property (nonatomic, strong) UIImageView *tick;
@end

@implementation SGRFontTile

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _plate = [[SGRFontPlate alloc] initWithRadius:SGRRadiusCard];
    _plate.userInteractionEnabled = NO;
    [self addSubview:_plate];
    _art = [UILabel new];
    _art.textAlignment = NSTextAlignmentCenter;
    _art.textColor = SGRPrimary();
    _art.userInteractionEnabled = NO;
    [self addSubview:_art];
    _name = [UILabel new];
    _name.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    _name.textColor = SGRPrimary();
    _name.adjustsFontSizeToFitWidth = YES;
    _name.minimumScaleFactor = 0.8;
    [self addSubview:_name];
    _meta = [UILabel new];
    _meta.font = [UIFont systemFontOfSize:12];
    _meta.textColor = SGRSecondary();
    [self addSubview:_meta];
    _tick = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill"]];
    _tick.tintColor = SGRAccent();
    _tick.hidden = YES;
    [self addSubview:_tick];
    [self refresh];
    return self;
}

- (void)setEntry:(SGRFontEntry *)entry {
    _entry = entry;
    [self refresh];
}

- (void)setDimmed:(BOOL)dimmed {
    _dimmed = dimmed;
    self.alpha = dimmed ? 0.45 : 1;
}

- (void)refresh {
    SGRFontEntry *entry = self.entry;
    self.art.text = @"Aa";
    self.art.font = [entry fontOfSize:30 weight:UIFontWeightRegular] ?: [UIFont systemFontOfSize:30 weight:UIFontWeightRegular];
    self.name.text = entry.name ?: @"Spotify's font";
    self.meta.text = entry ? (entry.isBuiltIn ? (entry.isInUse ? @"In use" : kindName(entry.kind)) : @"Your font") : @"System";
    self.tick.hidden = !entry.isInUse;
    self.accessibilityLabel = entry.name;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    if (entry.isInUse) self.accessibilityValue = @"In use";
    [self setNeedsLayout];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    self.plate.alpha = highlighted ? 0.7 : 1;
}

+ (CGFloat)plateHeightFor:(CGFloat)width {
    return MAX(72, MIN(120, width * 1.0));
}

+ (CGFloat)heightFor:(CGFloat)width {
    return [self plateHeightFor:width] + 40;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    CGFloat plateHeight = [[self class] plateHeightFor:width];
    self.plate.frame = CGRectMake(0, 0, width, plateHeight);
    self.art.frame = CGRectMake(8, 8, width - 16, plateHeight - 16);
    self.tick.frame = CGRectMake(width - 28, 8, 20, 20);
    self.name.frame = CGRectMake(0, plateHeight + 6, width, 18);
    self.meta.frame = CGRectMake(0, plateHeight + 24, width, 15);
}

@end

#pragma mark - hero

@interface SGRFontHero ()
@property (nonatomic, strong) SGRFontPlate *plate;
@property (nonatomic, strong) UILabel *specimen;
@property (nonatomic, strong) UILabel *name;
@property (nonatomic, strong) UILabel *designer;
@property (nonatomic, strong) UILabel *about;
@end

@implementation SGRFontHero

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _plate = [[SGRFontPlate alloc] initWithRadius:SGRRadiusCard];
    [self addSubview:_plate];
    _specimen = [UILabel new];
    _specimen.text = @"Aa Bb Cc\n1234";
    _specimen.numberOfLines = 2;
    _specimen.textAlignment = NSTextAlignmentCenter;
    _specimen.textColor = SGRPrimary();
    [_plate addSubview:_specimen];
    _name = [UILabel new];
    _name.font = [UIFont systemFontOfSize:22 weight:UIFontWeightBold];
    _name.textColor = SGRPrimary();
    [self addSubview:_name];
    _designer = [UILabel new];
    _designer.font = [UIFont systemFontOfSize:13];
    _designer.textColor = SGRSecondary();
    [self addSubview:_designer];
    _about = [UILabel new];
    _about.font = [UIFont systemFontOfSize:13];
    _about.textColor = SGRSecondary();
    _about.numberOfLines = 0;
    [self addSubview:_about];
    return self;
}

- (void)setEntry:(SGRFontEntry *)entry {
    _entry = entry;
    UIFont *specimen = [entry fontOfSize:40 weight:UIFontWeightRegular] ?: [UIFont systemFontOfSize:40 weight:UIFontWeightRegular];
    self.specimen.font = specimen;
    self.name.text = entry.name;
    self.designer.text = entry.designer;
    self.about.text = entry.about;
    [self setNeedsLayout];
}

+ (CGFloat)plateHeightFor:(SGRFontEntry *)entry width:(CGFloat)width {
    return 200;
}

+ (CGFloat)heightFor:(SGRFontEntry *)entry width:(CGFloat)width {
    CGFloat about = [entry.about boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin
                                          attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:13]} context:nil].size.height;
    return [self plateHeightFor:entry width:width] + 16 + 28 + 20 + ceil(about) + 16;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width;
    CGFloat plateHeight = [[self class] plateHeightFor:self.entry width:width];
    self.plate.frame = CGRectMake(0, 0, width, plateHeight);
    self.specimen.frame = CGRectInset(self.plate.bounds, 16, 16);
    CGFloat y = plateHeight + 16;
    self.name.frame = CGRectMake(0, y, width, 28); y += 28;
    self.designer.frame = CGRectMake(0, y, width, 18); y += 20;
    self.about.frame = CGRectMake(0, y, width, MAX(0, self.bounds.size.height - y - 8));
}

@end

#pragma mark - store header

@interface SGRFontStoreHeader ()
@end

@implementation SGRFontStoreHeader

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _kinds = [[UISegmentedControl alloc] initWithItems:@[@"All", @"Sans", @"Serif", @"Mono", @"Display", @"Hand"]];
    _kinds.selectedSegmentIndex = 0;
    [self addSubview:_kinds];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.kinds.frame = CGRectMake(16, 8, MAX(0, self.bounds.size.width - 32), 36);
}

@end

#pragma mark - grid row

@interface SGRFontRow : UITableViewCell
@property (nonatomic, copy) NSArray<SGRFontTile *> *tiles;
@end

@implementation SGRFontRow

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:reuseIdentifier])) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.contentView.backgroundColor = UIColor.clearColor;
    self.selectionStyle = UITableViewCellSelectionStyleNone;
    return self;
}

- (void)setTiles:(NSArray<SGRFontTile *> *)tiles {
    for (SGRFontTile *tile in _tiles) [tile removeFromSuperview];
    _tiles = [tiles copy];
    for (SGRFontTile *tile in _tiles) [self.contentView addSubview:tile];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width - 32;
    CGFloat gap = SGRGrid;
    CGFloat tileWidth = (width - gap) / 2;
    for (NSUInteger i = 0; i < self.tiles.count; i++) {
        SGRFontTile *tile = self.tiles[i];
        tile.frame = CGRectMake(16 + i * (tileWidth + gap), 4, tileWidth, [SGRFontTile heightFor:tileWidth]);
    }
}

@end

#pragma mark - store page

@interface SGRFontStorePage ()
@property (nonatomic, strong) SGRFontStoreHeader *header;
@property (nonatomic, copy) NSArray<SGRFontEntry *> *shown;
@property (nonatomic, copy) NSArray<NSArray *> *parts;
@property (nonatomic) SGRFontKind kind;
@property (nonatomic, strong) SGRFontImporter *importer;
@end

@implementation SGRFontStorePage

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStylePlain])) return nil;
    self.title = @"Fonts";
    _kind = SGRFontKindAll;
    _importer = [SGRFontImporter new];
    _importer.page = self;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemAdd target:self action:@selector(addFont)];
    self.header = [[SGRFontStoreHeader alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 52)];
    [self.header.kinds addTarget:self action:@selector(kindChanged) forControlEvents:UIControlEventValueChanged];
    self.header.table = self.tableView;
    [self.tableView registerClass:SGRFontRow.class forCellReuseIdentifier:@"font"];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(storeChanged:) name:SGRFontStoreChangedNotification object:nil];
    [self reload];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)addFont {
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFont] asCopy:YES];
    picker.delegate = self.importer;
    picker.allowsMultipleSelection = YES;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)kindChanged {
    self.kind = (SGRFontKind)self.header.kinds.selectedSegmentIndex;
    [self reload];
}

- (void)storeChanged:(NSNotification *)note {
    [self reload];
}

- (void)reload {
    SGRFontStore *store = SGRFontStore.shared;
    if (self.kind == SGRFontKindAll) {
        self.parts = @[store.yours, store.builtIns];
    } else {
        self.parts = @[[store entriesOfKind:self.kind]];
    }
    [self.tableView reloadData];
}

- (NSArray<SGRFontEntry *> *)partOf:(NSInteger)section {
    return section >= 0 && section < (NSInteger)self.parts.count ? self.parts[section] : @[];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return self.parts.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)ceil([self partOf:section].count / 2.0);
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = tableView.bounds.size.width - 32;
    return [SGRFontTile heightFor:(width - SGRGrid) / 2] + 8;
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section != 0) return nil;
    return self.header;
}

- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section {
    return section == 0 ? 52 : 0;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    SGRFontStore *store = SGRFontStore.shared;
    if (self.kind == SGRFontKindAll && section == 0 && !store.yours.count) {
        return @"Your fonts. A .ttf, .otf or .ttc file, or several of one family picked together.";
    }
    if (section == (NSInteger)self.parts.count - 1) return @"Fonts under the SIL Open Font License, each downloaded with its licence.";
    return nil;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SGRFontRow *row = [tableView dequeueReusableCellWithIdentifier:@"font" forIndexPath:indexPath];
    NSArray<SGRFontEntry *> *entries = [self partOf:indexPath.section];
    NSMutableArray<SGRFontTile *> *tiles = [NSMutableArray array];
    for (NSInteger i = indexPath.row * 2; i < MIN((NSInteger)entries.count, indexPath.row * 2 + 2); i++) {
        SGRFontTile *tile = [[SGRFontTile alloc] initWithFrame:CGRectZero];
        tile.entry = entries[i];
        tile.tag = i;
        [tile addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [tiles addObject:tile];
    }
    row.tiles = tiles;
    return row;
}

- (void)tapped:(SGRFontTile *)tile {
    NSInteger section = [self.tableView indexPathForRowAtPoint:[tile convertPoint:CGPointZero toView:self.tableView]].section;
    NSArray<SGRFontEntry *> *entries = [self partOf:section];
    if (tile.tag < 0 || tile.tag >= (NSInteger)entries.count) return;
    SGRFontDetailPage *page = [[SGRFontDetailPage alloc] initWithEntry:entries[tile.tag]];
    [self.navigationController pushViewController:page animated:YES];
}

@end

#pragma mark - detail

@interface SGRFontDetailPage ()
@property (nonatomic, strong) SGRFontEntry *entry;
@property (nonatomic, strong) SGRFontHero *hero;
@end

@implementation SGRFontDetailPage

- (instancetype)initWithEntry:(SGRFontEntry *)entry {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    _entry = entry;
    self.title = entry.name;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    CGFloat width = self.tableView.bounds.size.width - 32;
    self.hero = [[SGRFontHero alloc] initWithFrame:CGRectMake(0, 0, width, [SGRFontHero heightFor:self.entry width:width])];
    self.hero.entry = self.entry;
    UIView *wrapper = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, self.hero.bounds.size.height + 16)];
    self.hero.frame = CGRectMake(16, 8, width, self.hero.bounds.size.height);
    [wrapper addSubview:self.hero];
    self.tableView.tableHeaderView = wrapper;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(storeChanged:) name:SGRFontStoreChangedNotification object:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)storeChanged:(NSNotification *)note {
    [self reload];
}

- (void)reload {
    SGRFontEntry *fresh = nil;
    for (SGRFontEntry *entry in [SGRFontStore.shared.builtIns arrayByAddingObjectsFromArray:SGRFontStore.shared.yours]) {
        if ([entry.identifier isEqualToString:self.entry.identifier]) { fresh = entry; break; }
    }
    if (fresh) self.entry = fresh;
    self.hero.entry = self.entry;
    [self.tableView reloadData];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return 1;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return self.entry.isInUse ? (self.entry.isBuiltIn ? 0 : 1) : (self.entry.isBuiltIn ? 1 : 2);
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil];
    cell.textLabel.font = [UIFont systemFontOfSize:17];
    if (!self.entry.isInUse && indexPath.row == 0) {
        cell.textLabel.text = @"Use this font";
        cell.textLabel.textColor = SGRAccent();
    } else {
        cell.textLabel.text = @"Remove this font";
        cell.textLabel.textColor = UIColor.systemRedColor;
    }
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (!self.entry.isInUse && indexPath.row == 0) {
        [SGRFontStore.shared useEntry:self.entry];
        [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Remove this font?" message:self.entry.name preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Remove" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [SGRFontStore.shared removeEntry:self.entry];
        [self.navigationController popViewControllerAnimated:YES];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

#pragma mark - importer

@interface SGRFontImporter ()
@end

@implementation SGRFontImporter

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSString *problem = nil;
    BOOL read = [SGRFontStore.shared importURLs:urls problem:&problem];
    [controller dismissViewControllerAnimated:YES completion:nil];
    if (read || !problem) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"The font was not added" message:problem preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self.page presentViewController:alert animated:YES completion:nil];
}

@end
