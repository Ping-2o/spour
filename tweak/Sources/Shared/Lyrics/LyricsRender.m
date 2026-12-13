// The state of a shader's still and clip render (LyricsRender.h).
#import "LyricsRender.h"

@implementation SGLyricsRender
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _stillWaiters = [NSMutableArray array];
    _clipWaiters = [NSMutableArray array];
    return self;
}
@end
