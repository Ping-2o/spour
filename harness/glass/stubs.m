// What the glass harness does not compile: the font store SGRTokens asks for its typefaces. It has the
// system's fonts, which is all the glass around a glyph is looked at with here.
#import <UIKit/UIKit.h>

@interface SGRFontStore : NSObject
+ (instancetype)shared;
- (UIFont *)fontOfSize:(CGFloat)size weight:(UIFontWeight)weight;
@end

@implementation SGRFontStore
+ (instancetype)shared {
    static SGRFontStore *store;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ store = [SGRFontStore new]; });
    return store;
}
- (UIFont *)fontOfSize:(CGFloat)size weight:(UIFontWeight)weight {
    return [UIFont systemFontOfSize:size weight:weight];
}
@end
