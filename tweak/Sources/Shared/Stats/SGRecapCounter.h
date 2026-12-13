// A label that counts up to a number when its card is shown.
#import <UIKit/UIKit.h>

@interface SGRecapCounter : UILabel

// How a value is written; the default is the plain number.
@property (nonatomic, copy) NSString *(^formatter)(int64_t value);

- (void)countTo:(int64_t)value after:(NSTimeInterval)delay duration:(NSTimeInterval)duration;
- (void)tick:(NSTimer *)timer;

@end
