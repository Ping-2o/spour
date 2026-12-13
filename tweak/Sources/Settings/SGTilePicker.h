// A row of picture tiles to pick one from: the model of a tile, the tile itself and the strip that
// scrolls them. Ported from Chroma's settings shell (the look and cover pickers use them).
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, SGTileShape) {
    SGTileShapeCircle = 0,
    SGTileShapeRounded = 1,
    SGTileShapeWide = 5,
};

// One tile: what it says, its picture (drawn at the size it is asked for), the colour to fill in when
// it has no picture, whether it is the "add" tile, and a menu to show on a long press.
@interface SGTile : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) UIView *(^art)(CGSize size);
@property (nonatomic, strong) UIColor *color;
@property (nonatomic) BOOL plus;
@property (nonatomic, copy) UIMenu *(^menu)(void);
@end

@interface SGTileButton : UIControl
@property (nonatomic, readonly) SGTile *tile;
@property (nonatomic, readonly) SGTileShape shape;
@property (nonatomic, readonly) UIView *holder;
@property (nonatomic, readonly) UILabel *caption;
@property (nonatomic, readonly) CAShapeLayer *ring;
@property (nonatomic, readonly) CGSize drawn;
@property (nonatomic) BOOL picked;
- (instancetype)initWithTile:(SGTile *)tile shape:(SGTileShape)shape;
@end

@interface SGTileStrip : UIScrollView
@property (nonatomic, readonly) NSArray<SGTileButton *> *tiles;
@property (nonatomic, readonly) SGTileShape shape;
- (instancetype)initWithTiles:(NSArray<SGTile *> *)tiles shape:(SGTileShape)shape current:(NSInteger)current pick:(void (^)(NSInteger index))pick;
- (void)reload;
- (void)reloadAnimated:(BOOL)animated;
@end
