#import "SGAutoMixRemoteConfig.h"
#import "SGAMXAutoMix.h"
#import "Core/SGCore.h"

static NSString *const SGAMXCrossfadeKey = @"audio.crossfade_v2";
static NSString *const SGAMXCrossfadeTimeKey = @"audio.crossfade.time_v2";
static NSString *const SGAMXTouchedKey = @"spotifyglass.automix.remote-config.files";

static NSString *SGAMXRemoteConfigDirectory(void) {
    NSString *support = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES) firstObject];
    return [support stringByAppendingPathComponent:@"remote-config"];
}

static NSArray<NSString *> *SGAMXFiles(NSString *directory) {
    NSMutableArray *files = [NSMutableArray array];
    NSFileManager *manager = NSFileManager.defaultManager;
    NSDirectoryEnumerator *walk = [manager enumeratorAtPath:directory];
    for (NSString *relative in walk) {
        NSString *path = [directory stringByAppendingPathComponent:relative];
        BOOL isDirectory = NO;
        if ([manager fileExistsAtPath:path isDirectory:&isDirectory] && !isDirectory) [files addObject:path];
    }
    return files;
}

static id SGAMXRead(NSString *path, NSPropertyListFormat *format) {
    NSData *data = [NSData dataWithContentsOfFile:path];
    if (!data) return nil;
    id plist = [NSPropertyListSerialization propertyListWithData:data options:NSPropertyListMutableContainersAndLeaves
                                                         format:format error:NULL];
    if (plist) return plist;
    *format = (NSPropertyListFormat)0;
    return [NSJSONSerialization JSONObjectWithData:data options:NSJSONReadingMutableContainers error:NULL];
}

static BOOL SGAMXWrite(id object, NSString *path, NSPropertyListFormat format) {
    NSData *data = format
        ? [NSPropertyListSerialization dataWithPropertyList:object format:format options:0 error:NULL]
        : [NSJSONSerialization dataWithJSONObject:object options:0 error:NULL];
    return data && [data writeToFile:path atomically:YES];
}

// Sets the two keys wherever they appear; YES when something changed.
static BOOL SGAMXOverride(id node, BOOL enabled, NSInteger milliseconds) {
    BOOL changed = NO;
    if ([node isKindOfClass:NSDictionary.class] || [node isKindOfClass:NSMutableDictionary.class]) {
        NSMutableDictionary *dictionary = node;
        if (dictionary[SGAMXCrossfadeKey]) {
            dictionary[SGAMXCrossfadeKey] = @(enabled);
            changed = YES;
        }
        if (dictionary[SGAMXCrossfadeTimeKey]) {
            dictionary[SGAMXCrossfadeTimeKey] = @(milliseconds);
            changed = YES;
        }
        for (id key in [dictionary allKeys]) changed = SGAMXOverride(dictionary[key], enabled, milliseconds) || changed;
    } else if ([node isKindOfClass:NSArray.class]) {
        for (id child in node) changed = SGAMXOverride(child, enabled, milliseconds) || changed;
    }
    return changed;
}

void SGAutoMixRemoteConfigApply(BOOL enabled, NSInteger milliseconds) {
    NSString *directory = SGAMXRemoteConfigDirectory();
    if (![NSFileManager.defaultManager fileExistsAtPath:directory]) {
        SGLog(@"AutoMix: no remote configuration at %@", directory);
        return;
    }
    NSMutableArray<NSString *> *touched = [NSMutableArray array];
    for (NSString *path in SGAMXFiles(directory)) {
        if ([path hasSuffix:@".original"] || [path hasSuffix:@".written"]) continue;
        NSPropertyListFormat format = NSPropertyListBinaryFormat_v1_0;
        id object = SGAMXRead(path, &format);
        if (!object || !SGAMXOverride(object, enabled, milliseconds)) continue;
        NSString *original = [path stringByAppendingString:@".original"];
        if (![NSFileManager.defaultManager fileExistsAtPath:original]) {
            [[NSFileManager defaultManager] copyItemAtPath:path toPath:original error:NULL];
        }
        NSString *written = [path stringByAppendingString:@".written"];
        if (SGAMXWrite(object, written, format)) {
            [[NSFileManager defaultManager] replaceItemAtURL:[NSURL fileURLWithPath:path]
                                             withItemAtURL:[NSURL fileURLWithPath:written]
                                            backupItemName:nil options:0 resultingItemURL:NULL error:NULL];
            [touched addObject:path];
        }
    }
    if (touched.count) {
        NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
        NSMutableArray *known = [[store arrayForKey:SGAMXTouchedKey] mutableCopy] ?: [NSMutableArray array];
        for (NSString *path in touched) if (![known containsObject:path]) [known addObject:path];
        [store setObject:known forKey:SGAMXTouchedKey];
    }
}

void SGAutoMixRemoteConfigRestore(void) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSMutableArray<NSString *> *paths = [[store arrayForKey:SGAMXTouchedKey] mutableCopy] ?: [NSMutableArray array];
    // A run that died before recording its paths still left .original copies behind.
    for (NSString *file in SGAMXFiles(SGAMXRemoteConfigDirectory())) {
        if ([file hasSuffix:@".original"]) {
            NSString *path = [file substringToIndex:file.length - @".original".length];
            if (![paths containsObject:path]) [paths addObject:path];
        }
    }
    NSUInteger restored = 0;
    NSMutableArray<NSString *> *remaining = [NSMutableArray array];
    for (NSString *path in paths) {
        NSString *original = [path stringByAppendingString:@".original"];
        if (![NSFileManager.defaultManager fileExistsAtPath:original]) continue;
        if ([[NSFileManager defaultManager] replaceItemAtURL:[NSURL fileURLWithPath:path]
                                             withItemAtURL:[NSURL fileURLWithPath:original]
                                            backupItemName:nil options:0 resultingItemURL:NULL error:NULL]) {
            [[NSFileManager defaultManager] removeItemAtPath:[path stringByAppendingString:@".written"] error:NULL];
            restored++;
        } else {
            [remaining addObject:path];
        }
    }
    if (remaining.count) [store setObject:remaining forKey:SGAMXTouchedKey];
    else [store removeObjectForKey:SGAMXTouchedKey];
    if (restored) {
        SGLog(@"AutoMix: Spotify's remote configuration put back in %lu files", (unsigned long)restored);
    }
}
