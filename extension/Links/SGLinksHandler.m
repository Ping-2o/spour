// Safari hosts a web extension inside a real app extension, so this executable has to provide the
// NSExtensionRequestHandling entry point even though all of the behaviour is content.js. It completes
// the request immediately with nothing: the content script already handed the link to the app.
#import <Foundation/Foundation.h>

@interface SGLinksHandler : NSObject <NSExtensionRequestHandling>
@end

@implementation SGLinksHandler
- (void)beginRequestWithExtensionContext:(NSExtensionContext *)context {
    [context completeRequestReturningItems:@[] completionHandler:nil];
}
@end
