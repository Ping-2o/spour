// The redesign's tab bar as data: see BarModel.h. Ported from Chroma's SGRBarState, SGRBarLayout
// and SGRCapsuleStyle; the model is read off 01-core-dylib-members.md and the tab bar copy in
// 01-core-dylib-strings.md, since the dumps carry names and types but no code.
#import "BarModel.h"

static NSString *const kGroups = @"groups";
static NSString *const kCapsule = @"capsule";
static NSString *const kParts = @"parts";
static NSString *const kArtist = @"artist";
static NSString *const kProgress = @"progress";
static NSString *const kVersion = @"version";
static NSString *const kExpanded = @"expanded";
static NSString *const kContracted = @"contracted";
static NSString *const kLinked = @"linked";
static NSString *const kCapsuleStyle = @"capsuleStyle";
static NSString *const kLabels = @"labels";
static NSString *const kGestures = @"gestures";
static NSString *const kHeight = @"height";
static NSString *const kTint = @"tint";
static NSString *const kCover = @"cover";
static NSString *const kMarquee = @"marquee";
static NSString *const kSizes = @"sizes";

#pragma mark - SGRBarState

@implementation SGRBarState

- (instancetype)initWithGroups:(NSArray<NSArray<NSString *> *> *)groups
                   capsuleSlot:(NSInteger)capsuleSlot
                         parts:(NSArray<NSString *> *)parts
                        artist:(NSInteger)artist
                      progress:(NSInteger)progress {
    if (!(self = [super init])) return nil;
    _groups = [groups copy] ?: @[];
    _capsuleSlot = capsuleSlot;
    _parts = [parts copy] ?: @[];
    _artist = artist;
    _progress = progress;
    return self;
}

- (NSArray<NSString *> *)tabs {
    NSMutableArray<NSString *> *tabs = [NSMutableArray array];
    for (NSArray<NSString *> *group in _groups) [tabs addObjectsFromArray:group];
    return tabs;
}

- (BOOL)isCapsuleAtRow:(NSUInteger)row {
    return _capsuleSlot >= 0 && (NSUInteger)_capsuleSlot == row;
}

- (BOOL)capsuleInRow {
    if (_capsuleSlot < 0) return NO;
    if ((NSUInteger)_capsuleSlot >= _groups.count) return YES;
    return _groups[(NSUInteger)_capsuleSlot].count == 0;
}

- (NSUInteger)rowCount {
    return _groups.count + (self.capsuleInRow && (NSUInteger)_capsuleSlot >= _groups.count ? 1 : 0);
}

- (NSInteger)islandAtRow:(NSUInteger)row {
    return row < _groups.count ? (NSInteger)row : -1;
}

- (NSUInteger)rowOfIsland:(NSUInteger)island {
    return island;
}

- (NSInteger)islandOfTab:(NSString *)tabID {
    if (![tabID isKindOfClass:NSString.class]) return -1;
    for (NSUInteger i = 0; i < _groups.count; i++) {
        if ([_groups[i] containsObject:tabID]) return (NSInteger)i;
    }
    return -1;
}

- (id)copyWithZone:(NSZone *)zone {
    return [[SGRBarState alloc] initWithGroups:_groups capsuleSlot:_capsuleSlot parts:_parts artist:_artist progress:_progress];
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:SGRBarState.class]) return NO;
    SGRBarState *other = object;
    return [_groups isEqualToArray:other.groups] && _capsuleSlot == other.capsuleSlot
        && [_parts isEqualToArray:other.parts] && _artist == other.artist && _progress == other.progress;
}

- (NSUInteger)hash {
    return _groups.hash ^ (NSUInteger)_capsuleSlot ^ _parts.hash ^ (NSUInteger)(_artist * 31 + _progress);
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<state %@ capsule %ld parts %@ artist %ld progress %ld>",
            [_groups componentsJoinedByString:@" | "], (long)_capsuleSlot, [_parts componentsJoinedByString:@","],
            (long)_artist, (long)_progress];
}

// A state built from a plist-shaped dictionary, dropping anything that is not a list of strings.
static SGRBarState *stateFromDictionary(NSDictionary *dictionary) {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    NSMutableArray<NSArray<NSString *> *> *groups = [NSMutableArray array];
    for (id group in dictionary[kGroups]) {
        if (![group isKindOfClass:NSArray.class]) continue;
        NSMutableArray<NSString *> *tabs = [NSMutableArray array];
        for (id tab in (NSArray *)group) if ([tab isKindOfClass:NSString.class]) [tabs addObject:tab];
        if (tabs.count) [groups addObject:tabs];
    }
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (id part in dictionary[kParts]) if ([part isKindOfClass:NSString.class]) [parts addObject:part];
    NSInteger capsuleSlot = [dictionary[kCapsule] isKindOfClass:NSNumber.class] ? [dictionary[kCapsule] integerValue] : -1;
    NSInteger artist = [dictionary[kArtist] isKindOfClass:NSNumber.class] ? [dictionary[kArtist] integerValue] : -1;
    NSInteger progress = [dictionary[kProgress] isKindOfClass:NSNumber.class] ? [dictionary[kProgress] integerValue] : -1;
    return [[SGRBarState alloc] initWithGroups:groups capsuleSlot:capsuleSlot parts:parts artist:artist progress:progress];
}

- (NSDictionary *)dictionary {
    return @{kGroups: _groups ?: @[], kCapsule: @(_capsuleSlot), kParts: _parts ?: @[],
             kArtist: @(_artist), kProgress: @(_progress)};
}

@end

#pragma mark - SGRCapsuleStyle

@implementation SGRCapsuleStyle {
    NSDictionary<NSString *, NSNumber *> *_sizes;
}

- (instancetype)initWithHeight:(NSInteger)height tint:(NSInteger)tint cover:(NSInteger)cover marquee:(BOOL)marquee sizes:(NSDictionary<NSString *, NSNumber *> *)sizes {
    if (!(self = [super init])) return nil;
    _height = height;
    _tint = tint;
    _cover = cover;
    _marquee = marquee;
    _sizes = [sizes copy] ?: @{};
    return self;
}

- (NSInteger)sizeOfPart:(NSInteger)part {
    NSNumber *size = _sizes[[@(part) stringValue]];
    return size ? size.integerValue : 0;
}

- (instancetype)styleWithHeight:(NSInteger)height { return [[SGRCapsuleStyle alloc] initWithHeight:height tint:_tint cover:_cover marquee:_marquee sizes:_sizes]; }
- (instancetype)styleWithTint:(NSInteger)tint { return [[SGRCapsuleStyle alloc] initWithHeight:_height tint:tint cover:_cover marquee:_marquee sizes:_sizes]; }
- (instancetype)styleWithCover:(NSInteger)cover { return [[SGRCapsuleStyle alloc] initWithHeight:_height tint:_tint cover:cover marquee:_marquee sizes:_sizes]; }
- (instancetype)styleWithMarquee:(BOOL)marquee { return [[SGRCapsuleStyle alloc] initWithHeight:_height tint:_tint cover:_cover marquee:marquee sizes:_sizes]; }
- (instancetype)styleWithSize:(NSInteger)size ofPart:(NSInteger)part {
    NSMutableDictionary *sizes = [_sizes mutableCopy];
    sizes[[@(part) stringValue]] = @(size);
    return [[SGRCapsuleStyle alloc] initWithHeight:_height tint:_tint cover:_cover marquee:_marquee sizes:sizes];
}

- (id)copyWithZone:(NSZone *)zone { return [[SGRCapsuleStyle alloc] initWithHeight:_height tint:_tint cover:_cover marquee:_marquee sizes:_sizes]; }

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:SGRCapsuleStyle.class]) return NO;
    SGRCapsuleStyle *other = object;
    return _height == other.height && _tint == other.tint && _cover == other.cover
        && _marquee == other.marquee && [_sizes isEqualToDictionary:other->_sizes];
}

- (NSUInteger)hash { return (NSUInteger)_height * 31 + (NSUInteger)_tint * 7 + (NSUInteger)_cover + (_marquee ? 3 : 0) + _sizes.hash; }

@end

#pragma mark - SGRBarLayout

@interface SGRBarLayout ()
@property (nonatomic, readwrite) NSInteger version;
@property (nonatomic, readwrite) SGRBarState *expanded;
@property (nonatomic, readwrite) BOOL contractedLinked;
@property (nonatomic, readwrite) SGRBarState *contractedOwn;
@property (nonatomic, readwrite) SGRCapsuleStyle *capsule;
@property (nonatomic, readwrite) NSDictionary<NSString *, NSString *> *tabLabels;
@property (nonatomic, readwrite) NSDictionary<NSString *, NSNumber *> *gestures;
@end

@implementation SGRBarLayout

- (instancetype)initWithExpanded:(SGRBarState *)expanded
                     contracted:(SGRBarState *)contracted
                        capsule:(SGRCapsuleStyle *)capsule
                      tabLabels:(NSDictionary<NSString *, NSString *> *)tabLabels
                       gestures:(NSDictionary<NSString *, NSNumber *> *)gestures {
    if (!(self = [super init])) return nil;
    _version = 1;
    _expanded = expanded ?: [[SGRBarState alloc] initWithGroups:@[] capsuleSlot:-1 parts:@[] artist:-1 progress:-1];
    _contractedOwn = contracted ?: _expanded;
    _contractedLinked = contracted == nil;
    _capsule = capsule ?: [[SGRCapsuleStyle alloc] initWithHeight:0 tint:0 cover:0 marquee:NO sizes:@{}];
    _tabLabels = [tabLabels copy] ?: @{};
    _gestures = [gestures copy] ?: @{};
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    SGRBarLayout *copy = [[SGRBarLayout alloc] initWithExpanded:_expanded contracted:_contractedOwn capsule:_capsule tabLabels:_tabLabels gestures:_gestures];
    copy.contractedLinked = _contractedLinked;
    copy.version = _version;
    return copy;
}

- (BOOL)isEqual:(id)object {
    if (![object isKindOfClass:SGRBarLayout.class]) return NO;
    SGRBarLayout *other = object;
    return [_expanded isEqual:other.expanded] && _contractedLinked == other.contractedLinked
        && ((_contractedLinked && other.contractedLinked) || [_contractedOwn isEqual:other.contractedOwn])
        && [_capsule isEqual:other.capsule] && [_tabLabels isEqualToDictionary:other.tabLabels]
        && [_gestures isEqualToDictionary:other.gestures];
}

- (NSUInteger)hash {
    return _expanded.hash ^ _contractedOwn.hash ^ _capsule.hash ^ _tabLabels.hash ^ _gestures.hash ^ (_contractedLinked ? 1 : 0);
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<SGRBarLayout %@%@>", _expanded,
            _contractedLinked ? @" linked" : [@" contracted " stringByAppendingString:_contractedOwn.description]];
}

#pragma mark JSON

- (NSString *)JSONString {
    NSDictionary *json = @{
        kVersion: @(_version),
        kLinked: @(_contractedLinked),
        kExpanded: _expanded.dictionary,
        kContracted: _contractedOwn.dictionary,
        kCapsuleStyle: @{kHeight: @(_capsule.height), kTint: @(_capsule.tint), kCover: @(_capsule.cover),
                         kMarquee: @(_capsule.marquee), kSizes: @{}},
        kLabels: _tabLabels,
        kGestures: _gestures,
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:json options:0 error:NULL];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"";
}

+ (instancetype)layoutFromJSONString:(NSString *)json {
    if (![json isKindOfClass:NSString.class] || !json.length) return nil;
    NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary *object = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (![object isKindOfClass:NSDictionary.class]) return nil;
    SGRBarState *expanded = stateFromDictionary(object[kExpanded]);
    if (!expanded) return nil;
    SGRBarState *contracted = stateFromDictionary(object[kContracted]);
    NSDictionary *capsule = [object[kCapsuleStyle] isKindOfClass:NSDictionary.class] ? object[kCapsuleStyle] : nil;
    SGRCapsuleStyle *style = capsule ? [[SGRCapsuleStyle alloc] initWithHeight:[capsule[kHeight] integerValue]
                                                                        tint:[capsule[kTint] integerValue]
                                                                       cover:[capsule[kCover] integerValue]
                                                                     marquee:[capsule[kMarquee] boolValue]
                                                                       sizes:@{}] : nil;
    NSMutableDictionary *labels = [NSMutableDictionary dictionary];
    for (id key in object[kLabels]) if ([key isKindOfClass:NSString.class] && [object[kLabels][key] isKindOfClass:NSString.class]) labels[key] = object[kLabels][key];
    NSMutableDictionary *gestures = [NSMutableDictionary dictionary];
    for (id key in object[kGestures]) if ([key isKindOfClass:NSString.class] && [object[kGestures][key] isKindOfClass:NSNumber.class]) gestures[key] = object[kGestures][key];
    SGRBarLayout *layout = [[SGRBarLayout alloc] initWithExpanded:expanded contracted:contracted capsule:style tabLabels:labels gestures:gestures];
    layout.version = [object[kVersion] integerValue];
    layout.contractedLinked = contracted ? [object[kLinked] boolValue] : YES;
    return layout;
}

- (instancetype)validatedForTabs:(NSArray<NSString *> *)tabs fallback:(SGRBarLayout *)fallback {
    NSMutableSet<NSString *> *known = [NSMutableSet setWithArray:tabs ?: @[]];
    NSUInteger budget = MIN(tabs.count, SGRBarMaxTabs);
    NSMutableArray<NSArray<NSString *> *> *groups = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (NSArray<NSString *> *group in _expanded.groups) {
        NSMutableArray<NSString *> *kept = [NSMutableArray array];
        for (NSString *tab in group) {
            if (![known containsObject:tab] || [seen containsObject:tab] || seen.count >= budget) continue;
            [kept addObject:tab];
            [seen addObject:tab];
        }
        if (kept.count) [groups addObject:kept];
    }
    for (NSString *tab in tabs) {
        if (seen.count >= budget) break;
        if ([seen containsObject:tab]) continue;
        if (!groups.count) [groups addObject:[NSMutableArray array]];
        [(NSMutableArray *)groups.lastObject addObject:tab];
        [seen addObject:tab];
    }
    if (!groups.count) {
        if (fallback) return fallback;
        return self;
    }
    NSInteger capsuleSlot = _expanded.capsuleSlot;
    if (capsuleSlot >= (NSInteger)groups.count) capsuleSlot = groups.count - 1;
    SGRBarState *expanded = [[SGRBarState alloc] initWithGroups:groups capsuleSlot:capsuleSlot
                                                         parts:_expanded.parts artist:_expanded.artist progress:_expanded.progress];
    // Contracted keeps only what Expanded still has, when it is a state of its own.
    NSMutableArray<NSArray<NSString *> *> *contractedGroups = [NSMutableArray array];
    for (NSArray<NSString *> *group in _contractedOwn.groups) {
        NSMutableArray<NSString *> *kept = [NSMutableArray array];
        for (NSString *tab in group) if ([seen containsObject:tab]) [kept addObject:tab];
        if (kept.count) [contractedGroups addObject:kept];
    }
    SGRBarState *contracted = [[SGRBarState alloc] initWithGroups:contractedGroups
                                                      capsuleSlot:MIN(_contractedOwn.capsuleSlot, (NSInteger)contractedGroups.count)
                                                            parts:_contractedOwn.parts artist:_contractedOwn.artist progress:_contractedOwn.progress];
    SGRBarLayout *layout = [[SGRBarLayout alloc] initWithExpanded:expanded contracted:contracted capsule:_capsule tabLabels:_tabLabels gestures:_gestures];
    layout.contractedLinked = _contractedLinked;
    layout.version = _version;
    return layout;
}

#pragma mark states

- (SGRBarState *)stateFor:(SGRBarKind)kind selectedTab:(NSString *)selectedTab {
    SGRBarState *state = kind == SGRBarKindContracted && !_contractedLinked ? _contractedOwn : _expanded;
    if (kind != SGRBarKindContracted || _contractedLinked || !selectedTab) return state;
    // The selected tab leads the Contracted bar, so a tab picked on Expanded is still on screen.
    NSInteger island = [state islandOfTab:selectedTab];
    if (island < 0) return state;
    NSMutableArray<NSArray<NSString *> *> *groups = [state.groups mutableCopy];
    NSMutableArray<NSString *> *row = [groups[(NSUInteger)island] mutableCopy];
    [row removeObject:selectedTab];
    [row insertObject:selectedTab atIndex:0];
    groups[(NSUInteger)island] = row;
    return [[SGRBarState alloc] initWithGroups:groups capsuleSlot:state.capsuleSlot parts:state.parts artist:state.artist progress:state.progress];
}

- (BOOL)editable:(SGRBarKind)kind {
    return kind == SGRBarKindExpanded || !_contractedLinked;
}

- (SGRBarLayout *)with:(SGRBarElement)element kind:(SGRBarKind)kind {
    return self;
}

- (SGRBarDenial)admit:(SGRBarElement)element to:(NSUInteger)row kind:(SGRBarKind)kind {
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    if (row > state.groups.count) return SGRBarDenialNotThere;
    switch (element) {
        case SGRBarElementTab:
            return state.tabs.count >= SGRBarMaxTabs ? SGRBarDenialFull : (row >= SGRBarMaxIslands ? SGRBarDenialNoRoom : SGRBarDenialNone);
        case SGRBarElementCapsule:
            return SGRBarDenialNone;
        case SGRBarElementPart:
            return state.capsuleSlot >= 0 ? SGRBarDenialNone : SGRBarDenialNotThere;
        case SGRBarElementIsland:
            return row < state.groups.count ? SGRBarDenialNone : SGRBarDenialNotThere;
    }
    return SGRBarDenialKind;
}

#pragma mark edits

// A copy with one of the two states replaced.
- (SGRBarLayout *)withState:(SGRBarState *)state kind:(SGRBarKind)kind {
    SGRBarLayout *layout = [[SGRBarLayout alloc] initWithExpanded:kind == SGRBarKindExpanded ? state : _expanded
                                                       contracted:kind == SGRBarKindContracted ? state : _contractedOwn
                                                          capsule:_capsule tabLabels:_tabLabels gestures:_gestures];
    layout.contractedLinked = kind == SGRBarKindContracted ? NO : _contractedLinked;
    layout.version = _version;
    return layout;
}

static SGRBarLayout *denied(SGRBarLayout *layout, SGRBarDenial *denial, SGRBarDenial reason) {
    if (denial) *denial = reason;
    return layout;
}

- (SGRBarLayout *)insertingTab:(NSString *)tabID intoRow:(NSUInteger)row atIndex:(NSUInteger)index state:(SGRBarKind)kind denial:(SGRBarDenial *)denial {
    if (denial) *denial = SGRBarDenialNone;
    if (![tabID isKindOfClass:NSString.class] || !tabID.length) return denied(self, denial, SGRBarDenialKind);
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    NSMutableArray<NSArray<NSString *> *> *groups = [state.groups mutableCopy];
    BOOL present = NO;
    for (NSUInteger i = 0; i < groups.count; i++) {
        NSMutableArray<NSString *> *group = [groups[i] mutableCopy];
        if ([group containsObject:tabID]) {
            present = YES;
            [group removeObject:tabID];
            if (group.count) groups[i] = group; else [groups removeObjectAtIndex:i];
            break;
        }
    }
    if (!present && state.tabs.count >= SGRBarMaxTabs) return denied(self, denial, SGRBarDenialFull);
    if (row > groups.count) row = groups.count;
    if (row >= SGRBarMaxIslands && !present) return denied(self, denial, SGRBarDenialNoRoom);
    if (!groups.count) [groups addObject:[NSMutableArray array]];
    if (row == groups.count) [groups addObject:[NSMutableArray array]];
    NSMutableArray<NSString *> *target = [groups[row] mutableCopy];
    NSUInteger at = MIN(index, target.count);
    [target insertObject:tabID atIndex:at];
    groups[row] = target;
    NSInteger capsuleSlot = state.capsuleSlot;
    if (capsuleSlot < 0) capsuleSlot = 0;
    SGRBarState *next = [[SGRBarState alloc] initWithGroups:groups capsuleSlot:MIN(capsuleSlot, (NSInteger)groups.count)
                                                     parts:state.parts artist:state.artist progress:state.progress];
    return [self withState:next kind:kind];
}

- (SGRBarLayout *)insertingTab:(NSString *)tabID asIslandAt:(NSUInteger)row state:(SGRBarKind)kind denial:(SGRBarDenial *)denial {
    if (denial) *denial = SGRBarDenialNone;
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    if (state.tabs.count >= SGRBarMaxTabs) return denied(self, denial, SGRBarDenialFull);
    if (state.groups.count >= SGRBarMaxIslands) return denied(self, denial, SGRBarDenialNoRoom);
    if ([tabID isKindOfClass:NSString.class] && [state.tabs containsObject:tabID]) return denied(self, denial, SGRBarDenialKind);
    NSMutableArray<NSArray<NSString *> *> *groups = [state.groups mutableCopy];
    [groups insertObject:@[tabID ?: @""] atIndex:MIN(row, groups.count)];
    SGRBarState *next = [[SGRBarState alloc] initWithGroups:groups capsuleSlot:state.capsuleSlot
                                                     parts:state.parts artist:state.artist progress:state.progress];
    return [self withState:next kind:kind];
}

- (SGRBarLayout *)movingCapsuleToRow:(NSInteger)row state:(SGRBarKind)kind denial:(SGRBarDenial *)denial {
    if (denial) *denial = SGRBarDenialNone;
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    if (row < -1 || row > (NSInteger)state.groups.count) return denied(self, denial, SGRBarDenialNoRoom);
    SGRBarState *next = [[SGRBarState alloc] initWithGroups:state.groups capsuleSlot:row
                                                     parts:state.parts artist:state.artist progress:state.progress];
    return [self withState:next kind:kind];
}

- (SGRBarLayout *)splittingBeforeTab:(NSString *)tabID state:(SGRBarKind)kind denial:(SGRBarDenial *)denial {
    if (denial) *denial = SGRBarDenialNone;
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    NSInteger island = [state islandOfTab:tabID];
    if (island < 0) return denied(self, denial, SGRBarDenialNotThere);
    NSArray<NSString *> *group = state.groups[(NSUInteger)island];
    NSUInteger at = [group indexOfObject:tabID];
    if (at == 0) return denied(self, denial, SGRBarDenialNotThere);
    if (state.groups.count >= SGRBarMaxIslands) return denied(self, denial, SGRBarDenialNoRoom);
    NSMutableArray<NSArray<NSString *> *> *groups = [state.groups mutableCopy];
    groups[(NSUInteger)island] = [group subarrayWithRange:NSMakeRange(0, at)];
    [groups insertObject:[group subarrayWithRange:NSMakeRange(at, group.count - at)] atIndex:(NSUInteger)island + 1];
    SGRBarState *next = [[SGRBarState alloc] initWithGroups:groups
                                                capsuleSlot:state.capsuleSlot >= island + 1 ? state.capsuleSlot + 1 : state.capsuleSlot
                                                      parts:state.parts artist:state.artist progress:state.progress];
    return [self withState:next kind:kind];
}

- (SGRBarLayout *)mergingAfterRow:(NSUInteger)row state:(SGRBarKind)kind denial:(SGRBarDenial *)denial {
    if (denial) *denial = SGRBarDenialNone;
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    if (row + 1 >= state.groups.count) return denied(self, denial, SGRBarDenialNotThere);
    NSMutableArray<NSArray<NSString *> *> *groups = [state.groups mutableCopy];
    NSMutableArray<NSString *> *merged = [groups[row] mutableCopy];
    [merged addObjectsFromArray:groups[row + 1]];
    groups[row] = merged;
    [groups removeObjectAtIndex:row + 1];
    NSInteger capsuleSlot = state.capsuleSlot;
    if (capsuleSlot > (NSInteger)row) capsuleSlot--;
    SGRBarState *next = [[SGRBarState alloc] initWithGroups:groups capsuleSlot:MIN(capsuleSlot, (NSInteger)groups.count)
                                                     parts:state.parts artist:state.artist progress:state.progress];
    return [self withState:next kind:kind];
}

- (SGRBarLayout *)removingElement:(SGRBarElement)element state:(SGRBarKind)kind denial:(SGRBarDenial *)denial {
    if (denial) *denial = SGRBarDenialNone;
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    if (element == SGRBarElementCapsule) {
        return [self movingCapsuleToRow:-1 state:kind denial:denial];
    }
    if (element == SGRBarElementPart) {
        if (!state.parts.count) return denied(self, denial, SGRBarDenialNotThere);
        NSMutableArray *parts = [state.parts mutableCopy];
        [parts removeLastObject];
        SGRBarState *next = [[SGRBarState alloc] initWithGroups:state.groups capsuleSlot:state.capsuleSlot parts:parts
                                                        artist:MIN(state.artist, (NSInteger)parts.count - 1)
                                                      progress:MIN(state.progress, (NSInteger)parts.count - 1)];
        return [self withState:next kind:kind];
    }
    if (element == SGRBarElementTab) {
        if (state.tabs.count <= 1) return denied(self, denial, SGRBarDenialEmpty);
        NSMutableArray<NSArray<NSString *> *> *groups = [state.groups mutableCopy];
        for (NSInteger i = (NSInteger)groups.count - 1; i >= 0; i--) {
            NSMutableArray<NSString *> *group = [groups[(NSUInteger)i] mutableCopy];
            if (!group.count) continue;
            [group removeLastObject];
            if (group.count) groups[(NSUInteger)i] = group; else [groups removeObjectAtIndex:(NSUInteger)i];
            break;
        }
        SGRBarState *next = [[SGRBarState alloc] initWithGroups:groups
                                                    capsuleSlot:MIN(state.capsuleSlot, (NSInteger)groups.count)
                                                          parts:state.parts artist:state.artist progress:state.progress];
        return [self withState:next kind:kind];
    }
    if (element == SGRBarElementIsland) {
        if (!state.groups.count) return denied(self, denial, SGRBarDenialNotThere);
        NSMutableArray *groups = [state.groups mutableCopy];
        [groups removeLastObject];
        if (!groups.count) return denied(self, denial, SGRBarDenialEmpty);
        SGRBarState *next = [[SGRBarState alloc] initWithGroups:groups
                                                    capsuleSlot:MIN(state.capsuleSlot, (NSInteger)groups.count)
                                                          parts:state.parts artist:state.artist progress:state.progress];
        return [self withState:next kind:kind];
    }
    return self;
}

- (SGRBarLayout *)insertingPart:(NSString *)part atIndex:(NSInteger)index state:(SGRBarKind)kind denial:(SGRBarDenial *)denial {
    if (denial) *denial = SGRBarDenialNone;
    if (![part isKindOfClass:NSString.class] || !part.length) return denied(self, denial, SGRBarDenialKind);
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    NSMutableArray<NSString *> *parts = [state.parts mutableCopy];
    NSInteger at = index < 0 ? (NSInteger)parts.count : MIN(index, (NSInteger)parts.count);
    if ([parts containsObject:part]) [parts removeObject:part];
    [parts insertObject:part atIndex:(NSUInteger)at];
    NSInteger capsuleSlot = state.capsuleSlot >= 0 ? state.capsuleSlot : (NSInteger)state.groups.count;
    SGRBarState *next = [[SGRBarState alloc] initWithGroups:state.groups capsuleSlot:capsuleSlot parts:parts
                                                    artist:state.artist progress:state.progress];
    return [self withState:next kind:kind];
}

- (SGRBarLayout *)settingArtist:(NSInteger)artist state:(SGRBarKind)kind {
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    SGRBarState *next = [[SGRBarState alloc] initWithGroups:state.groups capsuleSlot:state.capsuleSlot parts:state.parts
                                                    artist:MAX(-1, MIN(artist, (NSInteger)state.parts.count - 1)) progress:state.progress];
    return [self withState:next kind:kind];
}

- (SGRBarLayout *)settingProgress:(NSInteger)progress state:(SGRBarKind)kind {
    SGRBarState *state = [self stateFor:kind selectedTab:nil];
    SGRBarState *next = [[SGRBarState alloc] initWithGroups:state.groups capsuleSlot:state.capsuleSlot parts:state.parts
                                                    artist:state.artist progress:MAX(-1, MIN(progress, (NSInteger)state.parts.count - 1))];
    return [self withState:next kind:kind];
}

- (SGRBarLayout *)settingCapsule:(SGRCapsuleStyle *)capsule {
    SGRBarLayout *layout = [[SGRBarLayout alloc] initWithExpanded:_expanded contracted:_contractedOwn capsule:capsule
                                                       tabLabels:_tabLabels gestures:_gestures];
    layout.contractedLinked = _contractedLinked;
    layout.version = _version;
    return layout;
}

- (SGRBarLayout *)settingLabel:(NSString *)label forTab:(NSString *)tabID {
    if (![tabID isKindOfClass:NSString.class]) return self;
    NSMutableDictionary *labels = [_tabLabels mutableCopy];
    if ([label isKindOfClass:NSString.class] && label.length) labels[tabID] = label; else [labels removeObjectForKey:tabID];
    SGRBarLayout *layout = [[SGRBarLayout alloc] initWithExpanded:_expanded contracted:_contractedOwn capsule:_capsule
                                                       tabLabels:labels gestures:_gestures];
    layout.contractedLinked = _contractedLinked;
    layout.version = _version;
    return layout;
}

- (SGRBarLayout *)settingAction:(SGRBarAction)action forElement:(NSString *)elementID gesture:(SGRBarGesture)gesture denial:(SGRBarDenial *)denial {
    if (denial) *denial = SGRBarDenialNone;
    if (![elementID isKindOfClass:NSString.class] || !elementID.length) return denied(self, denial, SGRBarDenialKind);
    NSMutableDictionary *gestures = [_gestures mutableCopy];
    gestures[[NSString stringWithFormat:@"%@:%ld", elementID, (long)gesture]] = @(action);
    SGRBarLayout *layout = [[SGRBarLayout alloc] initWithExpanded:_expanded contracted:_contractedOwn capsule:_capsule
                                                       tabLabels:_tabLabels gestures:gestures];
    layout.contractedLinked = _contractedLinked;
    layout.version = _version;
    return layout;
}

- (SGRBarLayout *)settingContractedLinked:(BOOL)linked {
    SGRBarLayout *layout = [[SGRBarLayout alloc] initWithExpanded:_expanded contracted:linked ? nil : _contractedOwn
                                                       capsule:_capsule tabLabels:_tabLabels gestures:_gestures];
    layout.contractedLinked = linked;
    layout.version = _version;
    return layout;
}

- (NSArray<NSString *> *)tabsDroppedWhenContracted {
    if (_contractedLinked) return @[];
    NSMutableArray *dropped = [_expanded.tabs mutableCopy];
    [dropped removeObjectsInArray:_contractedOwn.tabs];
    return dropped;
}

- (SGRBarAction)actionForElement:(NSString *)elementID gesture:(SGRBarGesture)gesture {
    NSNumber *action = _gestures[[NSString stringWithFormat:@"%@:%ld", elementID, (long)gesture]];
    return action ? (SGRBarAction)action.integerValue : (gesture == SGRBarGestureTap ? SGRBarActionTab : SGRBarActionPlayer);
}

- (BOOL)showsLabelForTab:(NSString *)tabID byDefault:(BOOL)fallback {
    NSString *label = _tabLabels[tabID];
    if (![label isKindOfClass:NSString.class]) return fallback;
    if (!label.length) return NO;
    return YES;
}

@end
