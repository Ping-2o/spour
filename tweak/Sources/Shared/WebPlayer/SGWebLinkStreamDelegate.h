// Web player: the delegate of the long-lived request the session opens to chroma.pw's live stream
// (/api/app/live/stream), which sends what the page should draw as newline-delimited JSON, one
// "data: {...}" event at a time. It reads the events out and hands each to the session; the session
// seals or opens them and never sees the URLSession's own bookkeeping.
//
// Recovered from Chroma's SGWebLinkStreamDelegate (an NSURLSessionDataDelegate with no ivars); the
// state and the handler are what this port adds to keep them.
//
// Threading: the URLSession calls it on its queue; the handlers run there, and the session moves what
// it delivers onto the main thread.
#import <Foundation/Foundation.h>

@class SGEsperantoStreamState;

@interface SGWebLinkStreamDelegate : NSObject <NSURLSessionDataDelegate>
@property (nonatomic, strong) SGEsperantoStreamState *state;
@property (nonatomic, copy) void (^onResponse)(NSHTTPURLResponse *response);
@property (nonatomic, copy) void (^onEvent)(NSDictionary *event);   // one parsed JSON event
@property (nonatomic, copy) void (^onEnd)(NSError *error);          // once, after the last event
- (instancetype)initWithState:(SGEsperantoStreamState *)state;
@end
