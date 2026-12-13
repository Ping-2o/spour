#import "Visualizer.h"
#import "Core/SGPrefs.h"

NSNotificationName const SGVisualizerShaderDidChangeNotification = @"spotifyglass.visualizer.shaderDidChange";
NSNotificationName const SGVisualizerParamsDidChangeNotification = @"spotifyglass.visualizer.paramsDidChange";
NSNotificationName const SGVisualizerShuffleDidChangeNotification = @"spotifyglass.visualizer.shuffleDidChange";
NSNotificationName const SGVisualizerCollectionsDidChangeNotification = @"spotifyglass.visualizer.collectionsDidChange";
NSNotificationName const SGVisualizerIgnoreHeatDidChangeNotification = @"spotifyglass.visualizer.ignoreHeatDidChange";
NSNotificationName const SGShaderImagesDidArriveNotification = @"spotifyglass.shaderImages.didArrive";

static void post(NSNotificationName name) {
    if (NSThread.isMainThread) [NSNotificationCenter.defaultCenter postNotificationName:name object:nil];
    else dispatch_async(dispatch_get_main_queue(), ^{ [NSNotificationCenter.defaultCenter postNotificationName:name object:nil]; });
}

NSString *SGVisualizerShaderID(void) {
    NSString *identifier = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyVisualizerShaderID];
    return identifier.length ? identifier : nil;
}

void SGSetVisualizerShaderID(NSString *identifier) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    if (identifier.length) [store setObject:identifier forKey:SGKeyVisualizerShaderID];
    else [store removeObjectForKey:SGKeyVisualizerShaderID];
    [store setObject:NSDate.date forKey:SGKeyVisualizerLastUsed];
    post(SGVisualizerShaderDidChangeNotification);
}

NSString *SGVisualizerShaderSource(void) {
    return [NSUserDefaults.standardUserDefaults stringForKey:SGKeyVisualizerShader];
}

void SGSetVisualizerShaderSource(NSString *source) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    if (source.length) [store setObject:source forKey:SGKeyVisualizerShader];
    else [store removeObjectForKey:SGKeyVisualizerShader];
    post(SGVisualizerShaderDidChangeNotification);
}

NSDictionary *SGVisualizerParams(void) {
    id params = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyVisualizerParams];
    return [params isKindOfClass:NSDictionary.class] ? params : @{};
}

id SGVisualizerParam(NSString *identifier, id fallback) {
    if (!identifier.length) return fallback;
    id value = SGVisualizerParams()[identifier];
    return value ?: fallback;
}

void SGSetVisualizerParam(NSString *identifier, id value) {
    if (!identifier.length) return;
    NSMutableDictionary *params = [SGVisualizerParams() mutableCopy];
    if (value) params[identifier] = value;
    else [params removeObjectForKey:identifier];
    SGSetVisualizerParams(params);
}

void SGSetVisualizerParams(NSDictionary *values) {
    [NSUserDefaults.standardUserDefaults setObject:values ?: @{} forKey:SGKeyVisualizerParams];
    post(SGVisualizerParamsDidChangeNotification);
}

NSArray<NSString *> *SGVisualizerList(NSString *key) {
    id list = [NSUserDefaults.standardUserDefaults objectForKey:key];
    if (![list isKindOfClass:NSArray.class]) return @[];
    NSMutableArray *strings = [NSMutableArray array];
    for (id item in list) if ([item isKindOfClass:NSString.class] && [item length]) [strings addObject:item];
    return strings;
}

void SGVisualizerSetList(NSString *key, NSArray<NSString *> *list) {
    [NSUserDefaults.standardUserDefaults setObject:list ?: @[] forKey:key];
    if ([key isEqualToString:SGKeyVisualizerCollections]) post(SGVisualizerCollectionsDidChangeNotification);
    else post(SGVisualizerShaderDidChangeNotification);
}

void SGVisualizerAddToList(NSString *key, NSString *identifier) {
    if (!identifier.length) return;
    NSMutableArray *list = [SGVisualizerList(key) mutableCopy];
    if ([list containsObject:identifier]) return;
    [list addObject:identifier];
    SGVisualizerSetList(key, list);
}

void SGVisualizerRemoveFromList(NSString *key, NSString *identifier) {
    NSMutableArray *list = [SGVisualizerList(key) mutableCopy];
    if (![list containsObject:identifier]) return;
    [list removeObject:identifier];
    SGVisualizerSetList(key, list);
}

BOOL SGVisualizerFavourite(NSString *identifier) {
    return identifier.length && [SGVisualizerList(SGKeyVisualizerFavourites) containsObject:identifier];
}

void SGVisualizerSetFavourite(NSString *identifier, BOOL favourite) {
    if (favourite) SGVisualizerAddToList(SGKeyVisualizerFavourites, identifier);
    else SGVisualizerRemoveFromList(SGKeyVisualizerFavourites, identifier);
}

static NSMutableDictionary<NSString *, NSArray<NSString *> *> *collectionMap(void) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyVisualizerCollections];
    NSMutableDictionary *map = [NSMutableDictionary dictionary];
    if ([stored isKindOfClass:NSDictionary.class]) {
        for (id name in stored) {
            id list = stored[name];
            if ([name isKindOfClass:NSString.class] && [list isKindOfClass:NSArray.class]) map[name] = list;
        }
    }
    return map;
}

static void storeCollectionMap(NSDictionary *map) {
    [NSUserDefaults.standardUserDefaults setObject:map forKey:SGKeyVisualizerCollections];
    post(SGVisualizerCollectionsDidChangeNotification);
}

NSArray<NSString *> *SGVisualizerCollectionNames(void) {
    return [collectionMap().allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)];
}

NSArray<NSString *> *SGVisualizerCollectionShaders(NSString *name) {
    if (!name.length) return @[];
    id list = collectionMap()[name];
    return [list isKindOfClass:NSArray.class] ? list : @[];
}

void SGVisualizerCreateCollection(NSString *name) {
    if (!name.length) return;
    NSMutableDictionary *map = collectionMap();
    if (map[name]) return;
    map[name] = @[];
    storeCollectionMap(map);
}

void SGVisualizerAddToCollection(NSString *name, NSString *identifier) {
    if (!name.length || !identifier.length) return;
    NSMutableDictionary *map = collectionMap();
    NSMutableArray *list = [map[name] mutableCopy] ?: [NSMutableArray array];
    if ([list containsObject:identifier]) return;
    [list addObject:identifier];
    map[name] = list;
    storeCollectionMap(map);
}

void SGVisualizerRemoveFromCollection(NSString *name, NSString *identifier) {
    NSMutableDictionary *map = collectionMap();
    NSMutableArray *list = [map[name] mutableCopy];
    if (![list containsObject:identifier]) return;
    [list removeObject:identifier];
    map[name] = list;
    storeCollectionMap(map);
}

BOOL SGVisualizerOn(void) {
    return SGEnabled(SGKeyVisualizer);
}

BOOL SGVisualizerShuffle(void) {
    return SGFlag(SGKeyVisualizerShuffle, NO);
}

void SGSetVisualizerShuffle(BOOL on) {
    SGSetEnabled(SGKeyVisualizerShuffle, on);
    post(SGVisualizerShuffleDidChangeNotification);
}

BOOL SGVisualizerShuffleNoRepeat(void) {
    return SGFlag(SGKeyVisualizerShuffleNoRepeat, YES);
}

BOOL SGVisualizerIgnoreHeat(void) {
    return SGFlag(SGKeyVisualizerIgnoreHeat, NO);
}

// Every shader shuffle may draw from: the favourites and the collections' members, then the recent
// ones, so a shader someone starred is not lost when a collection changes.
static NSArray<NSString *> *shufflePool(void) {
    NSMutableArray *pool = [NSMutableArray array];
    [pool addObjectsFromArray:SGVisualizerList(SGKeyVisualizerFavourites)];
    // A collection is either a flat list of shader identifiers or, as the picker saves a named one,
    // a dictionary from a collection's name to its list; both feed the pool.
    id collections = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyVisualizerCollections];
    if ([collections isKindOfClass:NSDictionary.class]) {
        for (id list in [collections allValues]) if ([list isKindOfClass:NSArray.class]) [pool addObjectsFromArray:list];
    } else {
        [pool addObjectsFromArray:SGVisualizerList(SGKeyVisualizerCollections)];
    }
    [pool addObjectsFromArray:SGVisualizerList(SGKeyVisualizerRecent)];
    NSMutableArray *unique = [NSMutableArray array];
    for (NSString *identifier in pool) if (![unique containsObject:identifier]) [unique addObject:identifier];
    return unique;
}

NSString *SGVisualizerShufflePick(BOOL remember) {
    NSArray<NSString *> *pool = shufflePool();
    if (!pool.count) return nil;
    NSArray<NSString *> *played = SGVisualizerList(SGKeyVisualizerShufflePlayed);
    NSMutableArray<NSString *> *left = [pool mutableCopy];
    if (SGVisualizerShuffleNoRepeat()) {
        for (NSString *identifier in played) [left removeObject:identifier];
        // Everything played: start the round again rather than repeating in place.
        if (!left.count) left = [pool mutableCopy];
    }
    NSString *pick = left[arc4random_uniform((uint32_t)left.count)];
    if (remember && pick) {
        NSMutableArray *next = [played mutableCopy];
        [next addObject:pick];
        if (next.count > pool.count) [next removeObjectsInRange:NSMakeRange(0, next.count - pool.count)];
        [NSUserDefaults.standardUserDefaults setObject:next forKey:SGKeyVisualizerShufflePlayed];
        post(SGVisualizerShuffleDidChangeNotification);
    }
    return pick;
}

NSDictionary *SGShaderImages(void) {
    id images = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyShaderImages];
    return [images isKindOfClass:NSDictionary.class] ? images : @{};
}

void SGSetShaderImages(NSDictionary *images) {
    [NSUserDefaults.standardUserDefaults setObject:images ?: @{} forKey:SGKeyShaderImages];
    post(SGShaderImagesDidArriveNotification);
}
