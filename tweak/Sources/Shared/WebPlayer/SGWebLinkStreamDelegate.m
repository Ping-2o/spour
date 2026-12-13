// Web player: the live stream's delegate (SGWebLinkStreamDelegate.h).
#import "SGWebLinkStreamDelegate.h"
#import "SGEsperantoStreamState.h"

@implementation SGWebLinkStreamDelegate {
    NSMutableData *_buffer;
    BOOL _ended;
}

- (instancetype)initWithState:(SGEsperantoStreamState *)state {
    if (!(self = [super init])) return nil;
    _state = state;
    _buffer = [NSMutableData data];
    return self;
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task
    didReceiveResponse:(NSURLResponse *)response
    completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    if ([response isKindOfClass:NSHTTPURLResponse.class] && self.onResponse) {
        self.onResponse((NSHTTPURLResponse *)response);
    }
    completionHandler(NSURLSessionResponseAllow);
}

- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    if (self.state.isOver) return;
    [_buffer appendData:data];
    // Events are separated by a blank line; a line that starts "data:" is the event's JSON.
    for (;;) {
        NSRange newline = [_buffer rangeOfData:[@"\n" dataUsingEncoding:NSUTF8StringEncoding]
                                       options:0 range:NSMakeRange(0, _buffer.length)];
        if (newline.location == NSNotFound) break;
        NSData *lineData = [_buffer subdataWithRange:NSMakeRange(0, newline.location)];
        [_buffer replaceBytesInRange:NSMakeRange(0, newline.location + newline.length) withBytes:NULL length:0];
        NSString *line = [[NSString alloc] initWithData:lineData encoding:NSUTF8StringEncoding];
        line = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (![line hasPrefix:@"data:"]) continue;
        NSString *json = [line substringFromIndex:5];
        json = [json stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSData *jsonData = [json dataUsingEncoding:NSUTF8StringEncoding];
        id event = jsonData ? [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:NULL] : nil;
        if ([event isKindOfClass:NSDictionary.class] && self.onEvent) self.onEvent(event);
    }
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if (_ended) return;
    _ended = YES;
    [self.state finish];
    if (self.onEnd) self.onEnd(error);
}

@end
