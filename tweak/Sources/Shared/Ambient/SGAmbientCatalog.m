#import "Shared/Ambient/SGAmbientCatalog.h"

@implementation SGAmbientCatalogSound

- (NSArray<SGAmbientFile *> *)files {
    NSMutableArray<SGAmbientFile *> *files = [NSMutableArray array];
    if (_bed) [files addObject:_bed];
    for (NSDictionary *event in _events) {
        SGAmbientFile *file = event[@"file"];
        if ([file isKindOfClass:SGAmbientFile.class] && ![files containsObject:file]) [files addObject:file];
    }
    return files;
}

@end

@implementation SGAmbientCatalogScene
@end
