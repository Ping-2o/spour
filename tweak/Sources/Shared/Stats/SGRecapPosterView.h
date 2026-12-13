// The shareable poster of a recap: the period, the time, the top song, artist and album, drawn the
// same on screen and into the image the share sheet takes.
#import <UIKit/UIKit.h>

@class SGRecap;

@interface SGRecapPosterView : UIView

@property (nonatomic, strong) SGRecap *recap;

- (UIImage *)image;

@end
