// The mixer opens wherever something asks for it, over the player or the bar: SGAmbientOpenNotification
// carries the host it was asked from (SGAmbientHost). Nothing opens it by itself.
#import "Core/SGCore.h"
#import "Redesigned/Ambient/SGRAmbientView.h"

%ctor {
    if (!SGRedesignedUI()) return;
    [NSNotificationCenter.defaultCenter addObserverForName:SGAmbientOpenNotification object:nil
        queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            SGAmbientHost host = (SGAmbientHost)[note.object integerValue];
            SGRAmbientPresent(host);
        }];
}
