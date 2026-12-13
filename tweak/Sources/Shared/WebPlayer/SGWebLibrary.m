// Web player: the page's library (SGWebLibrary.h).
#import "SGWebLibrary.h"

@implementation SGWebLibrary

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _refs = [NSMutableArray array];
    _idOfRef = [NSMutableDictionary dictionary];
    _refOfID = [NSMutableDictionary dictionary];
    _nameOfRef = [NSMutableDictionary dictionary];
    _favourites = [NSMutableSet set];
    _collections = [NSMutableArray array];
    _automatic = [NSMutableArray array];
    return self;
}

+ (instancetype)libraryWithMost:(NSUInteger)most {
    SGWebLibrary *library = [self new];
    library.collections = [NSMutableArray arrayWithCapacity:most];
    library.automatic = [NSMutableArray arrayWithCapacity:most];
    return library;
}

- (NSString *)idOfRef:(NSString *)ref {
    return ref ? _idOfRef[ref] : nil;
}

- (NSString *)refForID:(NSString *)identifier {
    return identifier ? _refOfID[identifier] : nil;
}

- (NSString *)nameOfRef:(NSString *)ref {
    return ref ? _nameOfRef[ref] : nil;
}

- (void)setName:(NSString *)name forRef:(NSString *)ref {
    if (!ref) return;
    if (name) _nameOfRef[ref] = name;
    else [_nameOfRef removeObjectForKey:ref];
}

// "spotify:playlist:37i9dQ" and "p:37i9dQ" both become "p:37i9dQ".
static NSString *refFromText(NSString *text) {
    if (![text isKindOfClass:NSString.class] || !text.length) return nil;
    NSString *kind = nil, *identifier = nil;
    NSArray<NSString *> *parts = [text componentsSeparatedByString:@":"];
    if (parts.count >= 3 && [parts[0] isEqualToString:@"spotify"]) {
        kind = parts[1], identifier = parts[2];
    } else if (parts.count == 2) {
        kind = parts[0], identifier = parts[1];
    } else {
        identifier = text;
    }
    if (!identifier.length) return nil;
    NSString *prefix = @"x";
    if ([kind isEqualToString:@"playlist"]) prefix = @"p";
    else if ([kind isEqualToString:@"album"]) prefix = @"a";
    else if ([kind isEqualToString:@"artist"]) prefix = @"r";
    else if ([kind isEqualToString:@"track"]) prefix = @"t";
    else if ([kind isEqualToString:@"show"]) prefix = @"s";
    else if ([kind isEqualToString:@"episode"]) prefix = @"e";
    else if (kind.length && !([kind isEqualToString:@"x"])) prefix = [kind substringToIndex:1];
    return [NSString stringWithFormat:@"%@:%@", prefix, identifier];
}

- (NSString *)identifierOfRef:(NSString *)ref {
    NSRange colon = [ref rangeOfString:@":"];
    return colon.location == NSNotFound ? ref : [ref substringFromIndex:colon.location + 1];
}

- (NSArray<NSString *> *)refsOf:(id)entry {
    NSMutableArray<NSString *> *refs = [NSMutableArray array];
    if ([entry isKindOfClass:NSString.class]) {
        NSString *ref = refFromText(entry);
        if (ref) [refs addObject:ref];
    } else if ([entry isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)entry) [refs addObjectsFromArray:[self refsOf:item]];
    } else if ([entry isKindOfClass:NSDictionary.class]) {
        NSDictionary *dictionary = entry;
        NSString *ref = refFromText(dictionary[@"ref"]);
        NSString *identifier = dictionary[@"id"];
        if (!ref && [identifier isKindOfClass:NSString.class]) {
            NSString *kind = dictionary[@"kind"];
            ref = refFromText(kind.length ? [NSString stringWithFormat:@"%@:%@", kind, identifier]
                                          : identifier);
        }
        NSString *name = dictionary[@"name"];
        if (ref) {
            [refs addObject:ref];
            if ([name isKindOfClass:NSString.class]) [self setName:name forRef:ref];
        }
    }
    return refs;
}

- (NSArray<NSString *> *)refsFrom:(id)entry {
    NSArray<NSString *> *refs = [self refsOf:entry];
    for (NSString *ref in refs) {
        NSString *identifier = [self identifierOfRef:ref];
        if (!identifier.length) continue;
        if (![_refs containsObject:ref]) [_refs addObject:ref];
        _idOfRef[ref] = identifier;
        _refOfID[identifier] = ref;
    }
    return refs;
}

- (void)take:(NSDictionary *)values {
    if (![values isKindOfClass:NSDictionary.class]) return;
    for (id entry in values[@"refs"]) [self refsFrom:entry];
    for (id entry in values[@"collections"]) {
        for (NSString *ref in [self refsFrom:entry]) {
            if (![_collections containsObject:ref]) [_collections addObject:ref];
        }
    }
    for (id entry in values[@"automatic"]) {
        for (NSString *ref in [self refsFrom:entry]) {
            if (![_automatic containsObject:ref]) [_automatic addObject:ref];
        }
    }
    for (id entry in values[@"favourites"]) {
        for (NSString *ref in [self refsFrom:entry]) [_favourites addObject:ref];
    }
}

- (NSDictionary *)values {
    return @{
        @"refs": _refs ?: @[],
        @"collections": _collections ?: @[],
        @"automatic": _automatic ?: @[],
        @"favourites": (_favourites ?: [NSSet set]).allObjects,
        @"names": _nameOfRef ?: @{},
    };
}

@end
