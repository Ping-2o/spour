// The fonts a lock screen style asks for, resolved once and kept: the engine measures and draws with
// them on every frame, so a spec that resolves twice would be a font lookup per word.
#import <CoreText/CoreText.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

// A spec is a string ("system", "rounded", "serif", "mono", a family name) or a dictionary with
// family, size, weight, italic and width. The resolver turns one into a UIFont; nil falls back to the
// system font at 17 pt, so a style with no fonts still draws.
@interface SGLSFonts : NSObject
- (instancetype)initWithResolver:(UIFont * (^)(id spec))resolver;
// The CTFont for a spec, at the size the spec carries (17 when it carries none). Retained by the cache.
- (CTFontRef)fontForSpec:(id)spec;
// The same, borrowed for measuring: the cache owns it.
- (UIFont *)uiFontForSpec:(id)spec;
@end
