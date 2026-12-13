// The line under the Adjust lyrics rows saying which output the song is playing through, kept up to
// date as the route changes (a speaker, headphones, AirPlay).
#import <UIKit/UIKit.h>

@interface SGRLyricsOutputNote : UIView
+ (CGFloat)height;
- (void)showOutput;
@end
