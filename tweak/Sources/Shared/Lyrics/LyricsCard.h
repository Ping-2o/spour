// One line as a card shows it: when it starts, its text, the lines either side of it, its
// translation, where it is in the song and when the next one begins (milliseconds).
#import <Foundation/Foundation.h>

@interface SGLyricsCard : NSObject
@property (nonatomic) NSInteger start, ordinal, nextStart;
@property (nonatomic, copy) NSString *text, *next, *prev, *translation;
@end
