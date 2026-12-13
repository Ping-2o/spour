// Search redesign: the views taken out of Spotify's tree and the constraints that held them, kept
// together so they can go back exactly where they were. Search rebuilds its result page often, so a
// view taken out for the redesign's layout is put back before Spotify lays it out again.
#import "Core/SGCore.h"
#import "Search.h"

@implementation SGRSearchTakenOut

+ (instancetype)takenOut:(NSArray<UIView *> *)views ties:(NSArray<NSLayoutConstraint *> *)ties {
    SGRSearchTakenOut *taken = [SGRSearchTakenOut new];
    taken.views = views ?: @[];
    taken.ties = ties ?: @[];
    return taken;
}

- (void)restore {
    for (UIView *view in self.views) {
        if (!view.superview) continue;
        view.hidden = NO;
        view.alpha = 1;
    }
    for (NSLayoutConstraint *tie in self.ties) {
        if (!tie.isActive) tie.active = YES;
    }
    self.views = @[];
    self.ties = @[];
}

@end
