// The shader picker: a grid of the shaders the mod knows (the default, the favourites, the recent and
// each collection), a search field and chips that narrow it. Picking one makes it the Visualizer's;
// holding one favourites it or takes it out of a collection. With `catalogKind` set it lists the
// Chroma catalog's shaders of that kind instead (scene, bar, logo...), shows their display names, and
// hands the pick to `chosen` when one is set rather than storing it as the Visualizer's.
#import <UIKit/UIKit.h>

@interface SGRShaderPickerCell : UICollectionViewCell
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *selectedIdentifier;
@property (nonatomic, readonly) UIImageView *still;
@property (nonatomic, readonly) UILabel *name;
@property (nonatomic, readonly) UILabel *badge;
@property (nonatomic, readonly) UIImageView *heart;
@property (nonatomic, readonly) UIImageView *check;
@end

@interface SGRShaderPicker : UIViewController
@property (nonatomic, copy) void (^picked)(NSString *identifier, BOOL favourite);
// One of SGShaderEntry's kinds: when set, the grid is the catalog's entries of it.
@property (nonatomic, copy) NSString *catalogKind;
// The identifier shown as chosen; defaults to the Visualizer's stored shader.
@property (nonatomic, copy) NSString *(^selection)(void);
// What a pick does; defaults to storing it as the Visualizer's shader.
@property (nonatomic, copy) void (^chosen)(NSString *identifier);
- (instancetype)initWithSource:(NSString *)source edit:(BOOL)editing;
- (void)newCollection;
@end
