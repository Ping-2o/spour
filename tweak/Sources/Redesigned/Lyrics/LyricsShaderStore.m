// The local lyrics shader store (LyricsShaderStore.h): the folder's shaders, the page listing them
// and the parameters each keeps.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/LyricsRenderer.h"
#import "Shared/Shader/SGShaderCatalog.h"
#import "LyricsShaderStore.h"
#import "LyricsStillTaker.h"
#import "LyricsStripWatch.h"

NSNotificationName const SGRLyricsShaderDidChangeNotification = @"spotifyglass.lyricsShaders.shaderDidChange";
NSNotificationName const SGRLyricsShaderStoreDidChangeNotification = @"spotifyglass.lyricsShaders.libraryDidChange";
NSNotificationName const SGRLyricsShaderParamsDidChangeNotification = @"spotifyglass.lyricsShaders.paramsDidChange";

NSString *SGRLyricsShaderFolder(void) {
    static NSString *folder;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
        folder = [documents stringByAppendingPathComponent:@"LyricsShaders"];
    });
    return folder;
}

#pragma mark - parameters

static NSDictionary<NSString *, NSDictionary *> *storedParams(void) {
    NSDictionary *params = [NSUserDefaults.standardUserDefaults dictionaryForKey:SGRKeyLyricsShaderParams];
    return [params isKindOfClass:NSDictionary.class] ? params : @{};
}

id SGRLyricsShaderParam(NSString *shader, NSString *identifier, id fallback) {
    if (!shader.length || !identifier.length) return fallback;
    NSDictionary *one = storedParams()[shader];
    if (![one isKindOfClass:NSDictionary.class]) return fallback;
    id value = one[identifier];
    return value ?: fallback;
}

void SGRSetLyricsShaderParam(NSString *shader, NSString *identifier, id value) {
    if (!shader.length || !identifier.length) return;
    NSMutableDictionary<NSString *, NSDictionary *> *params = [storedParams() mutableCopy];
    NSMutableDictionary *one = [params[shader] mutableCopy] ?: [NSMutableDictionary dictionary];
    if (value) one[identifier] = value;
    else [one removeObjectForKey:identifier];
    params[shader] = one;
    [NSUserDefaults.standardUserDefaults setObject:params forKey:SGRKeyLyricsShaderParams];
    [NSNotificationCenter.defaultCenter postNotificationName:SGRLyricsShaderParamsDidChangeNotification object:nil];
}

static UIColor *colorFromHex(NSString *text) {
    if (![text isKindOfClass:NSString.class] || ![text hasPrefix:@"#"]) return nil;
    unsigned long long hex = 0;
    NSScanner *scanner = [NSScanner scannerWithString:[text substringFromIndex:1]];
    if (![scanner scanHexLongLong:&hex]) return nil;
    NSUInteger digits = text.length - 1;
    double alpha = digits >= 8 ? (hex & 0xff) / 255.0 : 1;
    if (digits >= 8) hex >>= 8;
    return [UIColor colorWithRed:((hex >> 16) & 0xff) / 255.0 green:((hex >> 8) & 0xff) / 255.0
                           blue:(hex & 0xff) / 255.0 alpha:alpha];
}

static NSString *hexFromColor(UIColor *color) {
    CGFloat red = 0, green = 0, blue = 0, alpha = 0;
    if (![color getRed:&red green:&green blue:&blue alpha:&alpha] && [color getWhite:&red alpha:&alpha]) green = blue = red;
    return [NSString stringWithFormat:@"#%02X%02X%02X", (int)lround(red * 255), (int)lround(green * 255), (int)lround(blue * 255)];
}

UIColor *SGRLyricsShaderColor(NSString *shader, NSString *identifier, UIColor *fallback) {
    return colorFromHex(SGRLyricsShaderParam(shader, identifier, nil)) ?: fallback;
}

void SGRSetLyricsShaderColor(NSString *shader, NSString *identifier, UIColor *color) {
    SGRSetLyricsShaderParam(shader, identifier, color ? hexFromColor(color) : nil);
}

#pragma mark - the library

@implementation SGRLyricsShaderLibrary {
    NSArray<SGLyricsShaderInfo *> *_shaders;
}

+ (instancetype)shared {
    static SGRLyricsShaderLibrary *library;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ library = [SGRLyricsShaderLibrary new]; });
    return library;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    [self reload];
    return self;
}

- (NSArray<SGLyricsShaderInfo *> *)shaders {
    if (!_shaders) [self reload];
    return _shaders;
}

- (void)reload {
    NSMutableArray<SGLyricsShaderInfo *> *list = [NSMutableArray array];
    SGLyricsShaderInfo *builtIn = [SGLyricsShaderInfo new];
    builtIn.identifier = @"default";
    builtIn.name = @"Default";
    builtIn.author = @"Spour";
    builtIn.version = @"1";
    builtIn.summary = @"The lyrics drawn word by word.";
    builtIn.manifest = SGLyrDefaultManifest();
    [list addObject:builtIn];

    NSFileManager *files = NSFileManager.defaultManager;
    NSArray<NSString *> *names = [[files contentsOfDirectoryAtPath:SGRLyricsShaderFolder() error:NULL]
        sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
    for (NSString *name in names) {
        if ([name isEqualToString:@"default"]) continue;
        NSString *directory = [SGRLyricsShaderFolder() stringByAppendingPathComponent:name];
        BOOL isDirectory = NO;
        if (![files fileExistsAtPath:directory isDirectory:&isDirectory] || !isDirectory) continue;
        NSData *manifestData = [NSData dataWithContentsOfFile:[directory stringByAppendingPathComponent:@"manifest.json"]];
        NSString *problem = nil;
        SGLyrManifest *manifest = manifestData ? [SGLyrManifest manifestWithJSON:manifestData problem:&problem] : nil;
        SGLyricsShaderInfo *info = [SGLyricsShaderInfo new];
        info.identifier = name;
        info.name = manifest.name.length ? manifest.name : name;
        info.manifest = manifest;
        info.summary = manifest.summary;
        info.damage = manifest ? nil : (problem ?: @"No manifest.json beside its shader.metal.");
        [list addObject:info];
    }
    _shaders = list;
    [NSNotificationCenter.defaultCenter postNotificationName:SGRLyricsShaderStoreDidChangeNotification object:nil];
}

- (SGLyricsShaderInfo *)shaderFor:(NSString *)identifier {
    for (SGLyricsShaderInfo *info in self.shaders) if ([info.identifier isEqualToString:identifier]) return info;
    return nil;
}

- (NSString *)sourceFor:(NSString *)identifier {
    // The default is Chroma's lyrics contract (linemap) when the catalog carries it, the mod's
    // stand-in otherwise; an installed shader is its own file.
    if (!identifier.length || [identifier isEqualToString:@"default"]) {
        NSString *chroma = [SGShaderCatalog.sharedCatalog sourceNamed:@"linemap"];
        return chroma.length ? chroma : SGLyrDefaultShaderSource();
    }
    NSString *path = [[SGRLyricsShaderFolder() stringByAppendingPathComponent:identifier] stringByAppendingPathComponent:@"shader.metal"];
    NSString *source = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:NULL];
    return source.length ? source : SGLyrDefaultShaderSource();
}

@end

#pragma mark - the store page

@implementation SGRLyricsShaderStore {
    NSArray<SGLyricsShaderInfo *> *_shaders;
    NSMutableDictionary<NSString *, UIImage *> *_stills;
    SGRLyricsShaderStillTaker *_taker;
    SGRLyricsStripWatch *_watch;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    self.title = @"Lyrics shaders";
    _shaders = SGRLyricsShaderLibrary.shared.shaders;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload)
                                               name:SGRLyricsShaderStoreDidChangeNotification object:nil];
    return self;
}

// The rows' stills are drawn one at a time by the taker and kept, so a row scrolling back in has its
// picture at once. The strip above the list shows the same stills as tiles.
- (void)viewDidLoad {
    [super viewDidLoad];
    _stills = [NSMutableDictionary dictionary];
    __weak typeof(self) weakSelf = self;
    _taker = [[SGRLyricsShaderStillTaker alloc] initWithHost:self.view got:^(SGLyricsShaderInfo *info, UIImage *image) {
        if (!image) return;
        __strong typeof(weakSelf) strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf->_stills[info.identifier] = image;
        [strongSelf.tableView reloadData];
        [strongSelf->_watch changed];
    }];

    NSArray<SGLyricsShaderInfo *> *shaders = SGRLyricsShaderLibrary.shared.shaders;
    NSMutableArray<SGTile *> *tiles = [NSMutableArray arrayWithCapacity:shaders.count];
    for (SGLyricsShaderInfo *info in shaders) {
        SGTile *tile = [SGTile new];
        tile.title = info.name;
        tile.color = SGCardBackground();
        NSString *identifier = info.identifier;
        tile.art = ^UIView *(CGSize size) {
            UIImageView *view = [[UIImageView alloc] initWithFrame:CGRectMake(0, 0, size.width, size.height)];
            view.contentMode = UIViewContentModeScaleAspectFill;
            view.clipsToBounds = YES;
            __strong typeof(weakSelf) strongSelf = weakSelf;
            view.image = strongSelf ? strongSelf->_stills[identifier] : nil;
            return view;
        };
        [tiles addObject:tile];
    }
    SGTileStrip *strip = [[SGTileStrip alloc] initWithTiles:tiles shape:SGTileShapeWide current:-1 pick:^(NSInteger index) {
        if (index < 0 || index >= (NSInteger)shaders.count) return;
        [weakSelf pick:shaders[(NSUInteger)index]];
    }];
    _watch = [[SGRLyricsStripWatch alloc] initWithStrip:strip];
    _watch.frame = CGRectMake(0, 0, self.tableView.bounds.size.width, 120);
    _watch.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    strip.frame = _watch.bounds;
    strip.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [_watch addSubview:strip];
    self.tableView.tableHeaderView = _watch;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [_taker resume];
}

// Picking a shader, from a row or a tile: it is the one in use from now on.
- (void)pick:(SGLyricsShaderInfo *)info {
    [NSUserDefaults.standardUserDefaults setObject:info.identifier forKey:SGRKeyLyricsShader];
    [NSNotificationCenter.defaultCenter postNotificationName:SGRLyricsShaderDidChangeNotification object:info.identifier];
    [self.tableView reloadData];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)reload {
    _shaders = SGRLyricsShaderLibrary.shared.shaders;
    [self.tableView reloadData];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_shaders.count;
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return CGFLOAT_MIN;
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return SGSectionFooterHeight(table, [self footer]);
}

- (NSString *)footer {
    return [NSString stringWithFormat:@"Each shader is a folder in %@ with a manifest.json and a shader.metal that defines lyricsVertex and lyricsFragment.", SGRLyricsShaderFolder()];
}

- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    return SGSectionFooter(table, [self footer]);
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = SGDequeueCell(table, @"shader");
    SGLyricsShaderInfo *info = _shaders[(NSUInteger)path.row];
    SGFillCell(cell, info.name, info.damage.length ? info.damage : info.summary, info.damage.length ? SGRed() : nil, nil);
    UIImage *still = _stills[info.identifier];
    if (still) {
        UIListContentConfiguration *content = (UIListContentConfiguration *)cell.contentConfiguration;
        content.image = still;
        content.imageProperties.maximumSize = CGSizeMake(44, 30);
        content.imageProperties.cornerRadius = 5;
        cell.contentConfiguration = content;
    } else {
        [_taker want:info];
    }
    cell.accessoryType = [info.identifier isEqualToString:SGRLyricsShaderNow()] ? UITableViewCellAccessoryCheckmark : UITableViewCellAccessoryNone;
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    [self pick:_shaders[(NSUInteger)path.row]];
    [self.navigationController popViewControllerAnimated:YES];
}

@end

SGModRow *SGRLyricsShaderStoreRow(void) {
    return SGWithSymbol(SGPageRow(@"Lyrics shaders", ^UIViewController *{ return [SGRLyricsShaderStore new]; }),
                        @"square.stack.3d.up");
}
