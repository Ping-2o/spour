// The cells and layer that let a row's content spill past its card: a layer that never masks, the
// table cell that uses it, and the flag list's cell. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

// Spotify's list rounds each card by masking the cell's layer; this one keeps the mask off, so a
// switch or a pill that grows past the row still draws.
@interface SGModUnclippedLayer : CALayer
@end

@interface SGModOverflowCell : UITableViewCell
@end

// A row of the All flags list: its content is not clipped and its accessory keeps to the card's side
// margin however the row is sized.
@interface SGFlagCell : UITableViewCell
@end
