// Ambient starts with the app: the mix kept from the last launch comes back, and if it was playing
// it starts once the main run loop is up, when the audio session can be taken.
#import "Shared/Ambient/SGAmbient.h"

%ctor {
    dispatch_async(dispatch_get_main_queue(), ^{
        [[SGAmbient shared] startIfNeeded];
    });
}
