// The glyph hold (LyricsGlyphHold.h).
#import "LyricsGlyphHold.h"
#import "LyricsShader.h"

@implementation SGRLyricsGlyphHold

// The gesture works alongside the table's own pan, so a hold neither blocks scrolling nor is
// cancelled by it.
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
    return YES;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    return YES;
}

- (void)held:(UILongPressGestureRecognizer *)press {
    if (![self.glyph isKindOfClass:SGRLyricsShaderView.class]) return;
    SGRLyricsShaderView *view = (SGRLyricsShaderView *)self.glyph;
    if (press.state == UIGestureRecognizerStateBegan) view.flow = YES;
    else if (press.state == UIGestureRecognizerStateEnded || press.state == UIGestureRecognizerStateCancelled) view.flow = NO;
}

@end
