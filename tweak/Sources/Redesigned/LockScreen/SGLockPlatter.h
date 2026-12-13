// The lock screen's media platter: artwork, title, artist, a progress line and the transport, drawn
// the way iOS 26 draws the now playing widget on the lock screen.
#import <UIKit/UIKit.h>

@interface SGLockPlatter : UIView
@property (nonatomic, strong, readonly) UIImageView *art;
@property (nonatomic, strong, readonly) UIImageView *star;
@property (nonatomic, copy) NSString *subtitle;
// The star shows only when the style has a star button, and the art only when there is artwork.
@property (nonatomic) BOOL showsArt;
- (void)setTitle:(NSString *)title elapsed:(NSString *)elapsed left:(NSString *)left progress:(double)progress;
@end
