// The shader picker: a grid of the shaders the mod knows (the default, the favourites, the recent and
// each collection), a search field and chips that narrow it. Picking one makes it the Visualizer's;
// holding one favourites it or takes it out of a collection. There is no shader store behind it yet,
// so the list is what the settings have kept.
#import <UIKit/UIKit.h>

@interface SGRShaderPickerCell : UICollectionViewCell
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, readonly) UIImageView *still;
@property (nonatomic, readonly) UILabel *name;
@property (nonatomic, readonly) UILabel *badge;
@property (nonatomic, readonly) UIImageView *heart;
@property (nonatomic, readonly) UIImageView *check;
@end

@interface SGRShaderPicker : UIViewController
@property (nonatomic, copy) void (^picked)(NSString *identifier, BOOL favourite);
- (instancetype)initWithSource:(NSString *)source edit:(BOOL)editing;
- (void)newCollection;
@end
