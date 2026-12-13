// The lyrics preview above the Adjust lyrics rows: a fluid backdrop, the shader drawing the demo
// lines, and the playing track's name and artist over it (from SGKaraokeTrackFor, so it needs no
// player host of its own). Chroma's preview also carries the player's cover and controls and a
// heard-audio strip; this is the part that works inside a settings page.
#import <UIKit/UIKit.h>

@class SGRLyricsShaderView;

// The wash behind the preview: a slow gradient in the accent colour. Chroma's is a warp view from
// the visualizer; this one is its own layer so the lyrics area does not depend on that system.
@interface SGRLyricsPreviewFluid : UIView
@property (nonatomic) BOOL held;   // stops the wash, for a preview standing still
- (void)updatePace;
@end

@interface SGRLyricsPreview : UIView
@property (nonatomic, strong) SGRLyricsShaderView *shader;
@property (nonatomic, copy) NSString *note;
@property (nonatomic) NSInteger part;   // SGLyrPart the preview is for
- (instancetype)initWithPart:(NSInteger)part;
- (void)lookChanged;
+ (CGFloat)height;
@end
