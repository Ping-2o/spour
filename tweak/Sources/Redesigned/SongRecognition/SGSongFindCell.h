// A find in the Previous Finds list: cover, title and artist, how long was listened, a little
// waveform of the recording, and a ⋯ menu. While a find plays it shows the time instead.
#import <UIKit/UIKit.h>

@class SGSongFind;

@interface SGSongFindCell : UICollectionViewListCell
@property (nonatomic, readonly) UIButton *more;
@property (nonatomic, readonly) UIActivityIndicatorView *spinner;
- (void)show:(SGSongFind *)find note:(NSString *)note;
- (void)showPlaying:(BOOL)playing current:(BOOL)current time:(double)time;
@end
