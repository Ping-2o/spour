#import "Core/SGCore.h"
#import "SGQueueWatch.h"

@implementation SGQueueWatch

- (void)playerStateDidChange:(SPTPlayerState *)state {
    [self check];
}

- (void)playerDidReport:(SPTPlayerState *)state {
    [self check];
}

- (void)observeQueue {
    _observingQueue = YES;
    [self remember];
}

- (void)player:(id)player queueDidChange:(id)change {
    [self check];
}

- (NSString *)signature {
    SPTPlayerState *state = SGPlayerState();
    if (!state) return @"";
    NSMutableArray *parts = [NSMutableArray array];
    NSString *current = SGURIString(state.track.URI);
    if (current) [parts addObject:current];
    for (id track in state.future) {
        NSString *uri = SGURIString([track respondsToSelector:@selector(URI)] ? [track URI] : track);
        if (uri) [parts addObject:uri];
    }
    for (id track in state.reverse) {
        NSString *uri = SGURIString([track respondsToSelector:@selector(URI)] ? [track URI] : track);
        if (uri) [parts addObject:uri];
    }
    return [parts componentsJoinedByString:@"\n"];
}

- (void)remember {
    NSString *signature = [self signature];
    if (_stateKey) [NSUserDefaults.standardUserDefaults setObject:signature forKey:_stateKey];
}

- (void)check {
    if (!_observingQueue) {
        [self observeQueue];
        return;
    }
    NSString *signature = [self signature];
    NSString *stored = _stateKey ? [NSUserDefaults.standardUserDefaults stringForKey:_stateKey] : nil;
    if (stored && [stored isEqualToString:signature]) return;
    [self remember];
    if (_readKey) [NSNotificationCenter.defaultCenter postNotificationName:_readKey object:self];
}

@end
