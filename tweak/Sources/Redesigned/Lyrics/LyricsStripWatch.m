// The shader strip's watch (LyricsStripWatch.h): takes a still per shader and reloads the strip.
#import "LyricsStripWatch.h"
#import "LyricsShaderStore.h"
#import "LyricsStillTaker.h"

@implementation SGRLyricsStripWatch {
    NSMutableDictionary<NSString *, UIImage *> *_stills;
}

- (instancetype)initWithStrip:(SGTileStrip *)strip {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _strip = strip;
    _stills = [NSMutableDictionary dictionary];
    __weak typeof(self) weakSelf = self;
    _taker = [[SGRLyricsShaderStillTaker alloc] initWithHost:self got:^(SGLyricsShaderInfo *info, UIImage *image) {
        __strong typeof(weakSelf) self = weakSelf;
        if (!self || !image) return;
        self->_stills[info.identifier] = image;
        [self changed];
    }];
    return self;
}

- (UIImage *)stillFor:(NSString *)identifier {
    return identifier.length ? _stills[identifier] : nil;
}

- (void)changed {
    [self.strip reload];
    if (self.shown) self.shown();
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) return;
    for (SGLyricsShaderInfo *info in SGRLyricsShaderLibrary.shared.shaders) [self.taker want:info];
    [self.taker resume];
}

@end
