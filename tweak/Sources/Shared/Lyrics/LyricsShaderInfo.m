// A shader's listing and the ticket that hands out its view (LyricsShaderInfo.h).
#import "LyricsShaderInfo.h"

@implementation SGLyricsShaderInfo
- (NSArray<SGLyrParam *> *)params { return self.manifest.params ?: @[]; }
- (NSArray *)images { return self.manifest.images ?: @[]; }
- (NSString *)problem { return self.damage.length ? self.damage : nil; }
@end

@implementation SGLyricsShaderTicket
@end
