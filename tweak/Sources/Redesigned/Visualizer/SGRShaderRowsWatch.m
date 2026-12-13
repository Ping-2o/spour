#import "SGRShaderRowsWatch.h"
#import <objc/runtime.h>
#import "Settings/SGModPage.h"
#import "Shared/Visualizer/Visualizer.h"
#import "VisualizerKeys.h"

@implementation SGRShaderRowsWatch {
    NSPointerArray *_sections;
    NSArray<NSArray<SGModRow *> *(^)(SGModSection *)> *_builders;
    NSArray<id> *_tokens;
}

+ (void)watch:(NSArray<SGModSection *> *)sections
     building:(NSArray<NSArray<SGModRow *> *(^)(SGModSection *)> *)builders {
    SGRShaderRowsWatch *watch = [SGRShaderRowsWatch new];
    watch->_sections = [NSPointerArray weakObjectsPointerArray];
    for (SGModSection *section in sections) [watch->_sections addPointer:(__bridge void *)section];
    watch->_builders = [builders copy];
    NSArray<NSNotificationName> *names = @[
        SGVisualizerShaderDidChangeNotification, SGVisualizerParamsDidChangeNotification,
        SGVisualizerCollectionsDidChangeNotification, SGVisualizerShuffleDidChangeNotification,
        SGVisualizerIgnoreHeatDidChangeNotification, SGRBarShaderDidChangeNotification,
        SGRFluidLookDidChangeNotification,
    ];
    NSMutableArray *tokens = [NSMutableArray array];
    for (NSNotificationName name in names) {
        [tokens addObject:[NSNotificationCenter.defaultCenter addObserverForName:name object:nil
            queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) { [watch changed]; }]];
    }
    watch->_tokens = tokens;
    // The watch lives as long as the sections it watches, since nothing else holds it.
    for (SGModSection *section in sections) {
        objc_setAssociatedObject(section, nameKey(), watch, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void *nameKey(void) { static char key; return &key; }

- (void)dealloc {
    for (id token in _tokens) [NSNotificationCenter.defaultCenter removeObserver:token];
    _tokens = nil;
}

- (void)changed {
    if (!_builders.count) return;
    [_sections compact];
    for (NSUInteger index = 0; index < _sections.count; index++) {
        SGModSection *section = [_sections pointerAtIndex:index];
        if (!section) continue;
        NSArray<SGModRow *> *(^builder)(SGModSection *) = _builders[index % _builders.count];
        NSArray<SGModRow *> *rows = builder(section);
        if (rows) section.rows = rows;
    }
    [self readOut];
}

- (void)readOut {
    [_sections compact];
    for (NSUInteger index = 0; index < _sections.count; index++) {
        SGModSection *section = [_sections pointerAtIndex:index];
        for (SGModRow *row in section.rows) {
            // The page reads a row's value itself; asking it here keeps a live row's closure fresh
            // and lets it decide whether it still shows.
            if (row.value) (void)row.value();
            if (row.visible) (void)row.visible();
        }
    }
}
@end
