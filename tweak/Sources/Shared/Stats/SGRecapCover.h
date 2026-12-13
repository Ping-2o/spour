// A cover on a recap card: the item's artwork through the stats cover cache, round or square, with
// the note glyph until it arrives.
#import <UIKit/UIKit.h>

@class SGStatsItem;

@interface SGRecapCover : UIImageView

@property (nonatomic) BOOL round;

- (instancetype)initWithItem:(SGStatsItem *)item side:(CGFloat)side;
- (void)fill;

@end
