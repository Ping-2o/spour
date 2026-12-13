// Pieces of text derived from a line: a token of its romanization (the surface, its reading and
// where it is), and a translation's answer (a line per original, and how many were asked for).
#import <Foundation/Foundation.h>

@interface SGRomanizeToken : NSObject
@property (nonatomic) NSRange range;
@property (nonatomic, copy) NSString *surface, *reading, *fixed;
@property (nonatomic) BOOL han;   // the surface is a Han character, so its reading is the ruby
@end

@interface SGTranslationAnswer : NSObject
@property (nonatomic, copy) NSArray<NSString *> *lines;    // one per line asked for
@property (nonatomic, copy) NSDictionary<NSNumber *, NSString *> *byLine;   // or by the line's index
@property (nonatomic) NSInteger need;                      // how many lines were asked for
@end
