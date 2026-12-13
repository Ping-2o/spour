// The Workshop's lock screen styles, as a list on Spotify's own stack: the built-in three, then the
// ones downloaded to this phone. Tapping one makes it the lock screen's style.
#import <UIKit/UIKit.h>
#import "Settings/SGPage.h"

@interface SGLockStyleStore : SGPage
// `mine` lists only what was downloaded or shared, the way the Workshop's My uploads does.
- (instancetype)initOnMine:(BOOL)mine;
- (void)setStartingQuery:(NSString *)query;
@end
