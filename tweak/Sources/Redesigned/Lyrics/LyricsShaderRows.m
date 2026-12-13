// The shader store's note row (LyricsShaderRows.h).
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "LyricsShaderRows.h"

@implementation SGRLyricsShaderNoteRow
- (NSString *)title { return @"Lyrics shaders"; }
- (UIColor *)color { return SGGrey(); }
- (NSString *)symbol { return @"square.stack.3d.up"; }
@end
