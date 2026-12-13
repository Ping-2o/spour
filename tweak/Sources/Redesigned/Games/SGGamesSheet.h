// The Games sheet: the six games a playlist can be played at, opened from the playlist's ⋯ menu.
// One row each, all of them available -- Chroma kept five of them for Plus, spour has no paywall.
#import <UIKit/UIKit.h>
#import "Shared/Games/SGGames.h"

@interface SGGamesSheet : UIViewController
// `source` is any view on the playlist page: the songs and the picture are read from its page.
- (instancetype)initWithSource:(UIView *)source;
@end
