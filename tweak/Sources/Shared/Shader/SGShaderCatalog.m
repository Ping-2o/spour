#import "SGShaderCatalog.h"
#import "Core/SGCore.h"
#import <dlfcn.h>

static NSString *const SGShaderManifestName = @"manifest.json";

NSUInteger const SGShaderFrameLength = 304;
NSUInteger const SGShaderLyricsFrameBlockLength = 0x4a0;
NSUInteger const SGShaderLineBlockLength = 0xa0;
NSUInteger const SGShaderFullFrameBlockLength = 3616;

// The manifest writes a missing value as null: keep only real strings, numbers and arrays.
static NSString *SGManifestString(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static double SGManifestNumber(id value) {
    return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : 0;
}

static NSArray<NSString *> *SGManifestStrings(id value) {
    if (![value isKindOfClass:NSArray.class]) return @[];
    NSMutableArray<NSString *> *strings = [NSMutableArray array];
    for (id item in value) if ([item isKindOfClass:NSString.class]) [strings addObject:item];
    return strings;
}

static NSDictionary *SGShaderParamDictionary(NSDictionary *line);

SGShaderUse SGShaderUseFromTokens(NSArray<NSString *> *tokens) {
    static NSDictionary<NSString *, NSNumber *> *bits;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        bits = @{
            @"tilt": @(SGShaderUseTilt), @"mips": @(SGShaderUseMips),
            @"lyrics": @(SGShaderUseLyrics), @"clip": @(SGShaderUseClip),
            @"state": @(SGShaderUseState), @"hdr": @(SGShaderUseHDR),
            @"smooth": @(SGShaderUseSmooth),
        };
    });
    SGShaderUse uses = 0;
    for (id token in tokens) {
        if (![token isKindOfClass:NSString.class]) continue;
        NSNumber *bit = bits[((NSString *)token).lowercaseString];
        if (bit) uses |= (SGShaderUse)bit.unsignedIntegerValue;
    }
    return uses;
}

NSArray<NSString *> *SGShaderUseTokens(SGShaderUse uses) {
    NSArray<NSString *> *order = @[@"tilt", @"mips", @"lyrics", @"clip", @"state", @"hdr", @"smooth"];
    NSArray<NSNumber *> *bits = @[@(SGShaderUseTilt), @(SGShaderUseMips), @(SGShaderUseLyrics),
                                 @(SGShaderUseClip), @(SGShaderUseState), @(SGShaderUseHDR),
                                 @(SGShaderUseSmooth)];
    NSMutableArray<NSString *> *tokens = [NSMutableArray array];
    for (NSUInteger index = 0; index < order.count; index++) {
        if (uses & (SGShaderUse)bits[index].unsignedIntegerValue) [tokens addObject:order[index]];
    }
    return tokens;
}

NSString *SGShaderEntryPointVertex(SGShaderEntryPoint point) {
    switch (point) {
        case SGShaderEntryPointState: return @"chromaVertex";
        case SGShaderEntryPointLine: return @"chromaLineVertex";
        case SGShaderEntryPointBackground: return @"chromaBackgroundVertex";
        case SGShaderEntryPointHost: return @"chromaHostVertex";
        case SGShaderEntryPointPresent: return @"chromaPresentVertex";
        default: return @"chromaVertex";
    }
}

NSString *SGShaderEntryPointFragment(SGShaderEntryPoint point) {
    switch (point) {
        case SGShaderEntryPointState: return @"chromaStateFragment";
        case SGShaderEntryPointLine: return @"chromaLineFragment";
        case SGShaderEntryPointBackground: return @"chromaBackgroundFragment";
        case SGShaderEntryPointHost: return @"chromaHostCopy";
        case SGShaderEntryPointPresent: return @"chromaPresentFragment";
        default: return @"chromaFragment";
    }
}

MTLPixelFormat SGShaderHDRPixelFormat(void) { return MTLPixelFormatRGBA16Float; }
MTLPixelFormat SGShaderIntermediatePixelFormat(void) { return MTLPixelFormatRGBA8Unorm; }
MTLPixelFormat SGShaderPresentPixelFormat(void) { return MTLPixelFormatBGRA8Unorm; }

@interface SGShaderEntry ()
@property (nonatomic, copy) NSString *identifier, *name, *displayName, *kind, *summary;
@property (nonatomic) NSInteger contract;
@property (nonatomic) double frameRate, scale;
@property (nonatomic) SGShaderUse uses;
@property (nonatomic, copy) NSArray<SGShaderParam *> *params;
@property (nonatomic, copy) NSArray<SGShaderText *> *texts;
@property (nonatomic, copy) NSArray<SGShaderImage *> *images;
@property (nonatomic, copy) NSString *presetID;
@property (nonatomic) NSInteger presetVersion;
@property (nonatomic, copy) NSArray<NSString *> *presetTags;
@property (nonatomic, copy) NSString *source;
@property (nonatomic) BOOL downloaded;
@property (nonatomic, copy) NSString *directory;
@end

@implementation SGShaderEntry {
    NSString *_source;
}

// The embedded source is read the first time it is asked for; a downloaded shader already has it.
- (NSString *)source {
    if (!_source && self.directory.length && self.name.length) {
        NSString *path = [self.directory stringByAppendingPathComponent:[self.name stringByAppendingPathExtension:@"metal"]];
        _source = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    }
    return _source;
}

- (void)setSource:(NSString *)source { _source = [source copy]; }

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %@>", self.kind, self.identifier];
}
@end

// A manifest line as an entry: the embedded manifest's own keys, or a downloaded shader's JSON.
static SGShaderEntry *SGShaderEntryFromManifest(NSDictionary *line, NSString *directory, BOOL downloaded) {
    if (![line isKindOfClass:NSDictionary.class]) return nil;
    SGShaderEntry *entry = [SGShaderEntry new];
    entry.name = SGManifestString(line[@"name"]) ?: @"";
    entry.identifier = SGManifestString(line[@"identifier"]) ?: entry.name;
    entry.displayName = SGManifestString(line[@"displayName"]) ?: entry.name;
    entry.kind = SGManifestString(line[@"kind"]) ?: @"";
    entry.summary = SGManifestString(line[@"description"]) ?: (SGManifestString(line[@"summary"]) ?: @"");
    entry.contract = (NSInteger)SGManifestNumber(line[@"contract"]);
    double frameRate = SGManifestNumber(line[@"fps"]);
    entry.frameRate = frameRate > 0 ? frameRate : SGManifestNumber(line[@"frameRate"]);
    entry.scale = SGManifestNumber(line[@"scale"]);
    id uses = line[@"uses"];
    entry.uses = [uses isKindOfClass:NSArray.class] ? SGShaderUseFromTokens(uses)
        : [uses isKindOfClass:NSNumber.class] ? (SGShaderUse)[uses unsignedIntegerValue] : 0;
    entry.source = SGManifestString(line[@"source"]) ?: SGManifestString(line[@"msl"]);
    entry.directory = directory;
    entry.downloaded = downloaded ||
        ([line[@"downloaded"] isKindOfClass:NSNumber.class] && [line[@"downloaded"] boolValue]);

    NSMutableArray<SGShaderParam *> *params = [NSMutableArray array];
    for (NSDictionary *param in [line[@"params"] isKindOfClass:NSArray.class] ? line[@"params"] : @[]) {
        NSDictionary *normalized = SGShaderParamDictionary(param);
        SGShaderParam *parsed = normalized ? [SGShaderParam paramWithDictionary:normalized] : nil;
        if (parsed) [params addObject:parsed];
    }
    entry.params = params;
    NSMutableArray<SGShaderText *> *texts = [NSMutableArray array];
    for (NSDictionary *text in [line[@"texts"] isKindOfClass:NSArray.class] ? line[@"texts"] : @[]) {
        SGShaderText *parsed = [SGShaderText textWithDictionary:text];
        if (parsed) [texts addObject:parsed];
    }
    entry.texts = texts;
    NSMutableArray<SGShaderImage *> *images = [NSMutableArray array];
    for (NSDictionary *image in [line[@"images"] isKindOfClass:NSArray.class] ? line[@"images"] : @[]) {
        SGShaderImage *parsed = [SGShaderImage imageWithDictionary:image];
        if (parsed) [images addObject:parsed];
    }
    entry.images = images;

    NSDictionary *preset = [line[@"preset"] isKindOfClass:NSDictionary.class] ? line[@"preset"] : nil;
    entry.presetID = SGManifestString(preset[@"id"]);
    entry.presetVersion = (NSInteger)SGManifestNumber(preset[@"version"]);
    entry.presetTags = SGManifestStrings(preset[@"tags"]);
    return entry.name.length ? entry : nil;
}

// ShaderParts reads the manifest's string type and min/max as numbers: translate them first.
static NSDictionary *SGShaderParamDictionary(NSDictionary *line) {
    if (![line isKindOfClass:NSDictionary.class]) return nil;
    NSMutableDictionary *dictionary = [line mutableCopy];
    id type = dictionary[@"type"];
    if ([type isKindOfClass:NSString.class]) {
        NSDictionary<NSString *, NSNumber *> *types = @{
            @"float": @(SGShaderParamTypeNumber), @"number": @(SGShaderParamTypeNumber),
            @"toggle": @(SGShaderParamTypeToggle), @"color": @(SGShaderParamTypeColor),
            @"choice": @(SGShaderParamTypeChoice), @"text": @(SGShaderParamTypeText),
        };
        NSNumber *number = types[[type lowercaseString]];
        if (number) dictionary[@"type"] = number;
    }
    if (dictionary[@"min"] && !dictionary[@"minimum"]) dictionary[@"minimum"] = dictionary[@"min"];
    if (dictionary[@"max"] && !dictionary[@"maximum"]) dictionary[@"maximum"] = dictionary[@"max"];
    return dictionary;
}

@implementation SGShaderCatalog {
    NSRecursiveLock *_lock;
    id<MTLDevice> _device;
    NSString *_directory;
    NSArray<SGShaderEntry *> *_embedded;
    NSArray<SGShaderEntry *> *_entries;
    NSMutableDictionary<NSString *, id<MTLLibrary>> *_libraries;
    NSMutableDictionary<NSString *, id<MTLRenderPipelineState>> *_pipelines;
    NSString *_lastError;
    BOOL _loaded;
}

+ (instancetype)sharedCatalog {
    static SGShaderCatalog *catalog;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ catalog = [self new]; });
    return catalog;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _lock = [NSRecursiveLock new];
    _device = MTLCreateSystemDefaultDevice();
    _libraries = [NSMutableDictionary dictionary];
    _pipelines = [NSMutableDictionary dictionary];
    return self;
}

- (id<MTLDevice>)device { return _device; }

- (NSString *)lastError {
    [_lock lock];
    NSString *error = [_lastError copy];
    [_lock unlock];
    return error;
}

- (void)noteError:(NSString *)error {
    [_lock lock];
    _lastError = [error copy];
    [_lock unlock];
}

- (NSArray<SGShaderEntry *> *)entries {
    [_lock lock];
    [self loadIfNeeded];
    NSArray *entries = _entries;
    [_lock unlock];
    return entries;
}

- (SGShaderEntry *)entryNamed:(NSString *)name {
    if (!name.length) return nil;
    for (SGShaderEntry *entry in self.entries) {
        if ([entry.name isEqualToString:name] || [entry.identifier isEqualToString:name]) return entry;
    }
    return nil;
}

- (SGShaderEntry *)entryWithIdentifier:(NSString *)identifier {
    if (!identifier.length) return nil;
    for (SGShaderEntry *entry in self.entries) {
        if ([entry.identifier isEqualToString:identifier]) return entry;
    }
    return [self entryNamed:identifier];
}

- (NSArray<SGShaderEntry *> *)entriesOfKind:(NSString *)kind {
    if (!kind.length) return @[];
    NSMutableArray<SGShaderEntry *> *matches = [NSMutableArray array];
    for (SGShaderEntry *entry in self.entries) {
        if ([entry.kind caseInsensitiveCompare:kind] == NSOrderedSame) [matches addObject:entry];
    }
    return matches;
}

- (SGShaderEntry *)entryNamed:(NSString *)name kind:(NSString *)kind fallback:(NSString *)fallback {
    SGShaderEntry *entry = [self entryNamed:name];
    if (entry && (!kind.length || [entry.kind caseInsensitiveCompare:kind] == NSOrderedSame)) return entry;
    SGShaderEntry *fallbackEntry = [self entryNamed:fallback];
    // No choice at all is the normal default, not an error; a choice that is wrong or gone is.
    if (name.length) {
        NSString *error = [NSString stringWithFormat:@"no %@ shader %@, drawing %@",
                           kind ?: @"Chroma", name, fallbackEntry.name ?: fallback];
        [self noteError:error];
        SGLog(@"shaders: %@", error);
    }
    return fallbackEntry;
}

static void SGAddShaderRoot(NSMutableArray<NSString *> *paths, NSString *root) {
    if (!root.length) return;
    NSString *directory = [root stringByAppendingPathComponent:@"Chroma/Shaders"];
    if (![paths containsObject:directory]) [paths addObject:directory];
}

// Where the manifest may be. The IPA carries the tweak's resources in spotifyglass.bundle at the
// app bundle's root (not beside the dylib, which sits in Frameworks/), so the app bundle is asked
// first; then a bundle beside the dylib, the paths a jailbroken install uses, and the source tree
// for a run from the repo. The first directory with a manifest wins, so a shipped bundle is never
// shadowed by a developer's checkout.
NSArray<NSString *> *SGShaderSearchDirectories(void) {
    NSMutableArray<NSString *> *paths = [NSMutableArray array];
    for (NSBundle *bundle in @[[NSBundle mainBundle], [NSBundle bundleForClass:SGShaderCatalog.class]]) {
        NSURL *url = [bundle URLForResource:@"spotifyglass" withExtension:@"bundle"];
        if (url.path.length) SGAddShaderRoot(paths, url.path);
        SGAddShaderRoot(paths, [bundle.bundlePath stringByAppendingPathComponent:@"spotifyglass.bundle"]);
    }
    Dl_info info = {0};
    if (dladdr((__bridge const void *)(SGShaderCatalog.class), &info) && info.dli_fname) {
        NSString *dir = [NSString stringWithUTF8String:info.dli_fname].stringByDeletingLastPathComponent;
        if (dir.length) {
            SGAddShaderRoot(paths, [dir stringByAppendingPathComponent:@"spotifyglass.bundle"]);
            SGAddShaderRoot(paths, dir);
            // The tweak's dylib is in Frameworks/ in the app, the bundle one level up at its root.
            SGAddShaderRoot(paths, [dir stringByAppendingPathComponent:@"../spotifyglass.bundle"]);
            SGAddShaderRoot(paths, [dir stringByAppendingPathComponent:@".."]);
        }
    }
    for (NSString *root in @[@"/Library/Application Support/spotifyglass/spotifyglass.bundle",
                            @"/var/jb/Library/Application Support/spotifyglass/spotifyglass.bundle"]) {
        SGAddShaderRoot(paths, root);
    }
    // __FILE__ is absolute in a build that names the full path; if it is relative this is skipped
    // and the two relative paths below cover a run from the repo root or from tweak/.
    NSString *file = @__FILE__;
    if (file.isAbsolutePath) {
        NSString *tweak = file.stringByDeletingLastPathComponent;   // Shared/Shader
        tweak = tweak.stringByDeletingLastPathComponent;            // Shared
        tweak = tweak.stringByDeletingLastPathComponent;            // Sources
        tweak = tweak.stringByDeletingLastPathComponent;            // tweak
        [paths addObject:[tweak stringByAppendingPathComponent:@"Resources/Chroma/Shaders"]];
    }
    [paths addObject:@"tweak/Resources/Chroma/Shaders"];
    [paths addObject:@"Resources/Chroma/Shaders"];
    return paths;
}

// Called with the lock held.
- (void)loadIfNeeded {
    if (_loaded) return;
    _loaded = YES;
    for (NSString *directory in SGShaderSearchDirectories()) {
        NSString *path = [directory stringByAppendingPathComponent:SGShaderManifestName];
        NSData *data = [NSData dataWithContentsOfFile:path];
        if (!data) continue;
        NSDictionary *manifest = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![manifest isKindOfClass:NSDictionary.class]) continue;
        NSArray *shaders = manifest[@"shaders"];
        if (![shaders isKindOfClass:NSArray.class]) continue;
        NSMutableArray<SGShaderEntry *> *entries = [NSMutableArray array];
        for (NSDictionary *line in shaders) {
            SGShaderEntry *entry = SGShaderEntryFromManifest(line, directory, NO);
            if (entry) [entries addObject:entry];
        }
        if (!entries.count) continue;
        _directory = directory;
        _embedded = entries;
        _entries = entries;
        SGLog(@"shaders: %lu Chroma shaders from %@", (unsigned long)entries.count, directory);
        return;
    }
    _lastError = @"the Chroma shader manifest is not in the bundle or the source tree";
    SGLog(@"shaders: %@", _lastError);
}

- (NSString *)sourceNamed:(NSString *)name {
    return [self entryNamed:name].source;
}

- (id<MTLLibrary>)libraryForEntry:(SGShaderEntry *)entry {
    if (!entry) return nil;
    [_lock lock];
    NSString *key = entry.identifier.length ? entry.identifier : entry.name;
    id<MTLLibrary> library = key.length ? _libraries[key] : nil;
    if (!library) {
        NSString *source = entry.source;
        if (source.length && _device) {
            // Chroma compiles the lyrics path with Metal 2.4 and everything else with no options.
            MTLCompileOptions *options = nil;
            if (entry.uses & SGShaderUseLyrics || [entry.kind isEqualToString:@"lyrics"]) {
                options = [MTLCompileOptions new];
                options.languageVersion = MTLLanguageVersion2_4;
            }
            NSError *error = nil;
            library = [_device newLibraryWithSource:source options:options error:&error];
            if (library) _libraries[key] = library;
            else _lastError = [NSString stringWithFormat:@"%@ did not compile: %@", key, error.localizedDescription ?: @"?"];
        } else if (!_device) {
            _lastError = @"no Metal device";
        } else {
            _lastError = [NSString stringWithFormat:@"%@ has no source", key];
        }
    }
    [_lock unlock];
    return library;
}

- (id<MTLFunction>)functionNamed:(NSString *)function inEntry:(SGShaderEntry *)entry {
    if (!function.length) return nil;
    id<MTLFunction> found = [[self libraryForEntry:entry] newFunctionWithName:function];
    if (!found) [self noteError:[NSString stringWithFormat:@"%@ has no %@", entry.identifier, function]];
    return found;
}

- (id<MTLRenderPipelineState>)pipelineForEntry:(SGShaderEntry *)entry
                                       vertex:(NSString *)vertex
                                     fragment:(NSString *)fragment
                                  pixelFormat:(MTLPixelFormat)format
                                     blending:(BOOL)blending {
    if (!entry || !vertex.length || !fragment.length) return nil;
    NSString *key = [NSString stringWithFormat:@"%@|%@|%@|%lu|%d", entry.identifier, vertex, fragment,
                     (unsigned long)format, blending];
    [_lock lock];
    id<MTLRenderPipelineState> pipeline = _pipelines[key];
    [_lock unlock];
    if (pipeline) return pipeline;

    id<MTLFunction> vertexFunction = [self functionNamed:vertex inEntry:entry];
    id<MTLFunction> fragmentFunction = [self functionNamed:fragment inEntry:entry];
    if (!vertexFunction || !fragmentFunction || !_device) return nil;
    MTLRenderPipelineDescriptor *descriptor = [MTLRenderPipelineDescriptor new];
    descriptor.vertexFunction = vertexFunction;
    descriptor.fragmentFunction = fragmentFunction;
    MTLRenderPipelineColorAttachmentDescriptor *attachment = descriptor.colorAttachments[0];
    attachment.pixelFormat = format;
    if (blending) {
        // Chroma's per-site blend factors were not decoded; this is the usual straight-alpha
        // blend, the same one the mod's mark renderer already uses.
        attachment.blendingEnabled = YES;
        attachment.sourceRGBBlendFactor = MTLBlendFactorSourceAlpha;
        attachment.destinationRGBBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
        attachment.sourceAlphaBlendFactor = MTLBlendFactorOne;
        attachment.destinationAlphaBlendFactor = MTLBlendFactorOneMinusSourceAlpha;
    }
    NSError *error = nil;
    pipeline = [_device newRenderPipelineStateWithDescriptor:descriptor error:&error];
    [_lock lock];
    if (pipeline) _pipelines[key] = pipeline;
    else _lastError = [NSString stringWithFormat:@"%@ %@/%@ did not build: %@", entry.identifier, vertex,
                       fragment, error.localizedDescription ?: @"?"];
    [_lock unlock];
    return pipeline;
}

- (id<MTLRenderPipelineState>)lyricsPipelineForEntry:(SGShaderEntry *)entry
                                               pass:(NSString *)pass
                                             format:(MTLPixelFormat)format {
    if (!entry || !pass.length) return nil;
    SGShaderEntryPoint point = SGShaderEntryPointLine;
    BOOL blending = NO;
    if ([pass isEqualToString:@"line"] || [pass isEqualToString:@"lineMap"]) {
        // The two line passes share the line entry points; the map differs in its target, not its
        // functions.
        point = SGShaderEntryPointLine;
    } else if ([pass isEqualToString:@"backdrop"]) {
        point = SGShaderEntryPointBackground;
    } else if ([pass isEqualToString:@"over"]) {
        point = SGShaderEntryPointScene;
        blending = YES;
    } else if ([pass isEqualToString:@"keep"]) {
        return [self pipelineForEntry:entry vertex:SGShaderEntryPointVertex(SGShaderEntryPointScene)
                              fragment:SGShaderEntryPointFragment(SGShaderEntryPointState)
                           pixelFormat:format blending:NO];
    } else {
        [self noteError:[NSString stringWithFormat:@"unknown lyrics pass %@", pass]];
        return nil;
    }
    return [self pipelineForEntry:entry vertex:SGShaderEntryPointVertex(point)
                          fragment:SGShaderEntryPointFragment(point) pixelFormat:format blending:blending];
}

- (MTLPixelFormat)workingPixelFormatForEntry:(SGShaderEntry *)entry {
    return entry && (entry.uses & SGShaderUseHDR) ? SGShaderHDRPixelFormat() : SGShaderIntermediatePixelFormat();
}

- (NSIndexSet *)slotsForEntry:(SGShaderEntry *)entry attribute:(NSString *)attribute {
    static NSRegularExpression *expression;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        expression = [NSRegularExpression regularExpressionWithPattern:@"\\[\\[\\s*(buffer|texture)\\s*\\(\\s*(\\d+)\\s*\\)\\s*\\]\\]"
                                                               options:0 error:nil];
    });
    NSMutableIndexSet *slots = [NSMutableIndexSet indexSet];
    NSString *source = entry.source;
    if (!source.length) return slots;
    NSArray<NSTextCheckingResult *> *matches = [expression matchesInString:source options:0
                                                                    range:NSMakeRange(0, source.length)];
    for (NSTextCheckingResult *match in matches) {
        NSString *kind = [source substringWithRange:[match rangeAtIndex:1]];
        if (![kind isEqualToString:attribute]) continue;
        NSString *number = [source substringWithRange:[match rangeAtIndex:2]];
        [slots addIndex:(NSUInteger)number.integerValue];
    }
    return slots;
}

- (NSIndexSet *)bufferSlotsForEntry:(SGShaderEntry *)entry {
    return [self slotsForEntry:entry attribute:@"buffer"];
}

- (NSIndexSet *)textureSlotsForEntry:(SGShaderEntry *)entry {
    return [self slotsForEntry:entry attribute:@"texture"];
}

- (void)setServerEntries:(NSArray<SGShaderEntry *> *)downloaded {
    [_lock lock];
    [self loadIfNeeded];
    NSMutableArray<SGShaderEntry *> *merged = [_embedded mutableCopy] ?: [NSMutableArray array];
    for (SGShaderEntry *entry in downloaded) {
        if (![entry isKindOfClass:SGShaderEntry.class] || !entry.identifier.length) continue;
        NSUInteger index = [merged indexOfObjectPassingTest:^BOOL(SGShaderEntry *other, NSUInteger i, BOOL *stop) {
            return [other.identifier isEqualToString:entry.identifier];
        }];
        if (index != NSNotFound) [merged replaceObjectAtIndex:index withObject:entry];
        else [merged addObject:entry];
    }
    _entries = merged;
    [_lock unlock];
}

- (void)clearCache {
    [_lock lock];
    [_libraries removeAllObjects];
    [_pipelines removeAllObjects];
    [_lock unlock];
}

// The name-only calls the Visualizer's view uses.
- (id<MTLLibrary>)libraryNamed:(NSString *)name {
    return [self libraryForEntry:[self entryNamed:name]];
}

- (id<MTLFunction>)functionNamed:(NSString *)function inShader:(NSString *)name {
    return [self functionNamed:function inEntry:[self entryNamed:name]];
}

- (id<MTLRenderPipelineState>)pipelineNamed:(NSString *)name vertex:(NSString *)vertex
                                  fragment:(NSString *)fragment pixelFormat:(MTLPixelFormat)format {
    return [self pipelineForEntry:[self entryNamed:name] vertex:vertex fragment:fragment
                      pixelFormat:format blending:NO];
}

@end
