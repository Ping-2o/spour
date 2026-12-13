#import "SGRSheetMenu.h"

@implementation SGRSheetRow
@end

@implementation SGRSheetMenuRequest
@end

@implementation SGRSheetMenuSession
@end

@implementation SGRSheetMenuTakeover

// The poll timer is the one thing here with work of its own: it must not outlive the takeover.
- (void)dealloc {
    [_poll invalidate];
}

@end
