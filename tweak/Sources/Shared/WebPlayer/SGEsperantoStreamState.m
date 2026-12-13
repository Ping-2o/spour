// Web player: one stream's state (SGEsperantoStreamState.h).
#import "SGEsperantoStreamState.h"
#include <stdatomic.h>

@implementation SGEsperantoStreamState {
    _Atomic(bool) _over;
}

- (BOOL)isOver {
    return atomic_load(&_over);
}

- (BOOL)finish {
    bool expected = false;
    return atomic_compare_exchange_strong(&_over, &expected, true);
}

- (void)setClosed:(BOOL)closed {
    _closed = closed;
    if (closed) [self finish];
}

@end
