// A strip of shader tiles that fills itself in: each tile's picture is a still taken by the still
// taker (LyricsStillTaker.h), and the strip is reloaded as each one arrives. The store page puts it
// above its list.
#import <UIKit/UIKit.h>
#import "Settings/SGTilePicker.h"

@class SGRLyricsShaderStillTaker;

@interface SGRLyricsStripWatch : UIView
@property (nonatomic, strong) SGTileStrip *strip;
@property (nonatomic, strong) SGRLyricsShaderStillTaker *taker;
@property (nonatomic, copy) void (^shown)(void);   // the strip changed
- (instancetype)initWithStrip:(SGTileStrip *)strip;
- (void)changed;
// The still for a shader, nil until it is drawn: a tile's art block asks for it.
- (UIImage *)stillFor:(NSString *)identifier;
@end
