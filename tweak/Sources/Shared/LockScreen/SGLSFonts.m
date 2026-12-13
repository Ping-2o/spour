// See SGLSFonts.h.
#import <os/lock.h>
#import "Core/SGCore.h"
#import "SGLSFonts.h"

@implementation SGLSFonts {
    UIFont * (^_resolver)(id);
    NSMutableDictionary<NSString *, UIFont *> *_cache;
    struct os_unfair_lock_s _lock;
}

- (instancetype)initWithResolver:(UIFont * (^)(id))resolver {
    if ((self = [super init])) {
        _resolver = [resolver copy];
        _cache = [NSMutableDictionary dictionary];
        _lock = OS_UNFAIR_LOCK_INIT;
    }
    return self;
}

static NSString *CacheKey(id spec) {
    if ([spec isKindOfClass:NSString.class]) return spec;
    if ([spec isKindOfClass:NSDictionary.class]) {
        NSDictionary *dict = spec;
        NSArray *keys = [dict.allKeys sortedArrayUsingSelector:@selector(compare:)];
        NSMutableArray *parts = [NSMutableArray array];
        for (NSString *key in keys) [parts addObject:[NSString stringWithFormat:@"%@=%@", key, dict[key]]];
        return [parts componentsJoinedByString:@";"];
    }
    return spec ? [spec description] : @"system";
}

- (UIFont *)uiFontForSpec:(id)spec {
    NSString *key = CacheKey(spec);
    os_unfair_lock_lock(&_lock);
    UIFont *font = _cache[key];
    os_unfair_lock_unlock(&_lock);
    if (font) return font;

    font = _resolver ? _resolver(spec) : nil;
    if (!font) {
        CGFloat size = 17;
        if ([spec isKindOfClass:NSDictionary.class] && [spec[@"size"] respondsToSelector:@selector(doubleValue)]) size = [spec[@"size"] doubleValue];
        NSString *family = nil;
        if ([spec isKindOfClass:NSString.class]) family = spec;
        else if ([spec isKindOfClass:NSDictionary.class]) family = spec[@"family"];
        UIFontWeight weight = UIFontWeightRegular;
        if ([spec isKindOfClass:NSDictionary.class]) {
            id asked = spec[@"weight"];
            if ([asked isKindOfClass:NSNumber.class]) weight = [asked doubleValue] >= 600 ? UIFontWeightBold : ([asked doubleValue] >= 500 ? UIFontWeightSemibold : UIFontWeightRegular);
            else if ([asked isKindOfClass:NSString.class]) weight = [asked isEqual:@"bold"] ? UIFontWeightBold : ([asked isEqual:@"medium"] ? UIFontWeightMedium : UIFontWeightRegular);
        }
        if ([family isEqual:@"mono"]) font = [UIFont monospacedSystemFontOfSize:size weight:weight];
        else if ([family isEqual:@"serif"]) font = [UIFont fontWithName:@"NewYork-Regular" size:size] ?: [UIFont systemFontOfSize:size weight:weight];
        else if ([family isEqual:@"rounded"]) font = [UIFont systemFontOfSize:size weight:weight];
        else if (family.length && ![family isEqual:@"system"]) font = [UIFont fontWithName:family size:size] ?: [UIFont systemFontOfSize:size weight:weight];
        else font = [UIFont systemFontOfSize:size weight:weight];
        if ([spec isKindOfClass:NSDictionary.class] && [spec[@"italic"] boolValue]) {
            font = [UIFont italicSystemFontOfSize:font.pointSize];
        }
    }
    os_unfair_lock_lock(&_lock);
    _cache[key] = font;
    os_unfair_lock_unlock(&_lock);
    return font;
}

- (CTFontRef)fontForSpec:(id)spec {
    return (__bridge CTFontRef)[self uiFontForSpec:spec];
}

@end
