// The shader look (LyricsShaderLook.h).
#import "LyricsShaderLook.h"
#import "LyricsDocument.h"

@implementation SGLyricsShaderLook

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _textSize = 28;
    _spacing = 1;
    _otherScale = 0.72;
    _backing = 0.7;
    _blur = 0.6;
    _dim = 0.45;
    _glow = 0.35;
    _sung = UIColor.whiteColor;
    _unsung = [UIColor.whiteColor colorWithAlphaComponent:0.45];
    _accent = UIColor.systemGreenColor;
    _order = @[@(SGLyrPartLyrics), @(SGLyrPartPronunciation), @(SGLyrPartTranslation)];
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    SGLyricsShaderLook *copy = [[SGLyricsShaderLook allocWithZone:zone] init];
    copy.textSize = self.textSize;
    copy.spacing = self.spacing;
    copy.otherScale = self.otherScale;
    copy.backing = self.backing;
    copy.blur = self.blur;
    copy.dim = self.dim;
    copy.glow = self.glow;
    copy.sung = self.sung;
    copy.unsung = self.unsung;
    copy.accent = self.accent;
    copy.order = self.order;
    copy.sweepsEstimates = self.sweepsEstimates;
    copy.landscape = self.landscape;
    return copy;
}

- (NSString *)layoutKey {
    return [NSString stringWithFormat:@"%.2f|%.2f|%.2f|%.2f|%.2f|%@|%d|%d", self.textSize, self.spacing,
            self.otherScale, self.backing, self.blur, [self.order componentsJoinedByString:@","],
            self.sweepsEstimates, self.landscape];
}

@end
