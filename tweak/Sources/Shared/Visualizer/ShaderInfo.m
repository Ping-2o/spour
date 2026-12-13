#import "ShaderInfo.h"
#import "ShaderParts.h"

@implementation SGShaderInfo
+ (instancetype)infoWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    SGShaderInfo *info = [SGShaderInfo new];
    info.identifier = dictionary[@"identifier"] ?: dictionary[@"id"];
    info.name = dictionary[@"name"] ?: info.identifier;
    info.author = dictionary[@"author"];
    info.version = dictionary[@"version"];
    info.summary = dictionary[@"summary"];
    info.kind = (SGShaderKind)[dictionary[@"kind"] integerValue];
    info.frameRate = [dictionary[@"frameRate"] doubleValue];
    info.scale = [dictionary[@"scale"] doubleValue];
    info.uses = (NSUInteger)[dictionary[@"uses"] unsignedIntegerValue];
    info.params = dictionary[@"params"] ?: @[];
    info.texts = dictionary[@"texts"] ?: @[];
    info.images = dictionary[@"images"] ?: @[];
    info.needsLyrics = [dictionary[@"needsLyrics"] boolValue];
    info.installed = dictionary[@"installed"];
    info.barLayers = (NSUInteger)[dictionary[@"barLayers"] unsignedIntegerValue];
    info.barOverflow = [dictionary[@"barOverflow"] doubleValue];
    info.barIdle = [dictionary[@"barIdle"] doubleValue];
    info.damage = dictionary[@"damage"];
    info.owner = dictionary[@"owner"];
    info.heldSource = dictionary[@"heldSource"];
    info.previewSession = (NSUInteger)[dictionary[@"previewSession"] unsignedIntegerValue];
    return info.identifier.length ? info : nil;
}

+ (NSArray<SGShaderInfo *> *)infosWithDictionaries:(NSArray<NSDictionary *> *)dictionaries {
    NSMutableArray *infos = [NSMutableArray array];
    for (id dictionary in dictionaries) {
        SGShaderInfo *info = [self infoWithDictionary:dictionary];
        if (info) [infos addObject:info];
    }
    return infos;
}

- (NSString *)problem {
    if (_damage.length) return _damage;
    if (!_identifier.length) return @"no identifier";
    return nil;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %@>", NSStringFromClass(self.class), _identifier];
}
@end

@implementation SGShaderRefresh
- (NSString *)summary {
    if (_error) return _error.localizedDescription;
    NSMutableArray *parts = [NSMutableArray array];
    if (_added) [parts addObject:[NSString stringWithFormat:@"%lu added", (unsigned long)_added]];
    if (_updated) [parts addObject:[NSString stringWithFormat:@"%lu updated", (unsigned long)_updated]];
    if (_removed) [parts addObject:[NSString stringWithFormat:@"%lu removed", (unsigned long)_removed]];
    if (_downloadsUpdated) [parts addObject:[NSString stringWithFormat:@"%lu downloads", (unsigned long)_downloadsUpdated]];
    if (_takenDown) [parts addObject:[NSString stringWithFormat:@"%lu taken down", (unsigned long)_takenDown]];
    if (_problems.count) [parts addObject:[NSString stringWithFormat:@"%lu problem%@", (unsigned long)_problems.count, _problems.count == 1 ? @"" : @"s"]];
    return parts.count ? [parts componentsJoinedByString:@", "] : @"Up to date";
}
@end
