// Web player: starts the page at launch when the switch is on, since the link has to answer while
// Spotify runs in the background. The web view is made a moment later, once the app is up.
#import "Core/SGCore.h"
#import "WebPlayer.h"

%ctor {
    %init;
    if (!SGFlag(SGKeyWebPlayer, NO)) return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        SGWebPlayerStart();
    });
}
