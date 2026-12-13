// Web player: the state of one stream to the page, so a session that is still opening can be closed
// without racing the thread that is reading it. `closed` is set once, by the side that closes it;
// `lifetime` is whatever the stream holds while it runs (the URLSession task, the delegate); `over`
// is the atomic flag the reader checks before it delivers anything more.
//
// Recovered from Chroma's SGEsperantoStreamState: ivars _over (_Atomic BOOL), _closed (BOOL) and
// _lifetime (id), with closed and lifetime the properties.
//
// Threading: closed, lifetime and over may be touched from any thread.
#import <Foundation/Foundation.h>

@interface SGEsperantoStreamState : NSObject
@property (nonatomic) BOOL closed;
@property (nonatomic, strong) id lifetime;   // the task or object kept alive with the stream
// The atomic flag: YES once the stream has ended, one way or another.
@property (atomic, readonly, getter=isOver) BOOL over;
// Answers YES the first time it is called, and marks the stream over; a later call answers NO.
- (BOOL)finish;
@end
