// The play button of a settings preview: a glyph and the word Play, or the glyph alone, round or
// square, on a fill or glass. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

@interface SGRSettingsPreviewPlay : UIView
@property (nonatomic, readonly) NSInteger playLook;
@property (nonatomic, readonly) UIColor *pageAccent;
@property (nonatomic, readonly) BOOL glyphOnly;
@property (nonatomic, readonly) BOOL rounded;
- (void)setPlayLook:(NSInteger)look;
- (void)setPageAccent:(UIColor *)accent;
- (void)setContentColor:(UIColor *)color;
- (void)setGlyphOnly:(BOOL)glyphOnly;
- (void)setRounded:(BOOL)rounded;
- (void)setFill:(UIColor *)fill;
- (void)setGlass:(BOOL)glass tint:(UIColor *)tint;
@end
