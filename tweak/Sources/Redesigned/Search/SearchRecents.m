// Search redesign: the recent searches and their clear button. What was searched is kept in
// spotifyglass.redesign.search.recentSearches, newest first, as dictionaries with the query, the title
// that was opened and its URI; a bare query has only the first. The list is small and capped, and the
// same query again moves to the front rather than piling up.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

static const NSUInteger kRecentLimit = 8;

NSArray<NSDictionary *> *SGRSearchRecentEntries(void) {
    NSArray *stored = [NSUserDefaults.standardUserDefaults arrayForKey:SGRKeySearchRecentsData];
    NSMutableArray<NSDictionary *> *entries = [NSMutableArray array];
    for (id entry in stored) {
        if ([entry isKindOfClass:NSDictionary.class]) {
            NSString *query = ((NSDictionary *)entry)[@"query"];
            if (query.length) [entries addObject:entry];
        } else if ([entry isKindOfClass:NSString.class] && ((NSString *)entry).length) {
            [entries addObject:@{@"query": entry}];
        }
    }
    return entries;
}

void SGRSearchRememberQuery(NSString *query, NSString *title, NSString *uri) {
    if (!query.length) return;
    NSMutableArray<NSDictionary *> *entries = [SGRSearchRecentEntries() mutableCopy];
    [entries filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *entry, NSDictionary *bindings) {
        return ![entry[@"query"] isEqualToString:query];
    }]];
    NSMutableDictionary *entry = [NSMutableDictionary dictionaryWithObject:query forKey:@"query"];
    if (title.length) entry[@"title"] = title;
    if (uri.length) entry[@"uri"] = uri;
    [entries insertObject:entry atIndex:0];
    while (entries.count > kRecentLimit) [entries removeLastObject];
    [NSUserDefaults.standardUserDefaults setObject:entries forKey:SGRKeySearchRecentsData];
}

void SGRSearchForgetRecents(void) {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:SGRKeySearchRecentsData];
}

@implementation SGRRecentsClear

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.tintColor = SGRSecondary();
    self.accessibilityLabel = @"Clear recent searches";
    if (@available(iOS 13.0, *)) {
        [self setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    }
    [self addTarget:self action:@selector(clear) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)clear {
    SGRSearchForgetRecents();
    [NSNotificationCenter.defaultCenter postNotificationName:@"SGRSearchRecentsCleared" object:self];
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.12 animations:^{
        self.alpha = highlighted ? 0.5 : 1;
    }];
}

@end
