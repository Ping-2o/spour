// Keeps a settings page's shader rows in step with the shader keys: when the picked shader, its
// parameters, the collections or a look changes, each watched section rebuilds its rows from its
// builder and the rows' values are read out again. It has no caller to keep it: +watch:building:
// attaches one to the sections themselves.
#import <Foundation/Foundation.h>

@class SGModSection, SGModRow;

@interface SGRShaderRowsWatch : NSObject
+ (void)watch:(NSArray<SGModSection *> *)sections
     building:(NSArray<NSArray<SGModRow *> *(^)(SGModSection *section)> *)builders;
- (void)changed;
- (void)readOut;
@end
