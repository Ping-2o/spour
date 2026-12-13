// The store page's shell: the layer that lets a shelf spill out of its cell, the glass badge, the menu
// button, the title view and the kind chips. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

// A helper with no behaviour of its own: it only refuses to mask.
@interface SGStoreUnmaskedLayer : CALayer
@end

// A small glass badge: a glyph and a word, its width sized to both.
@interface SGStoreGlassBadge : UIControl
@property (nonatomic, readonly) UIImageView *glyph;
@property (nonatomic, readonly) UILabel *word;
- (CGFloat)widthFor:(CGFloat)width;
@end

// A button that tells its owner when its context menu opens and closes.
@interface SGStoreMenuButton : UIButton
@property (nonatomic, copy) void (^menuShown)(BOOL shown);
@end

// The large or small title of the store list, kept under the table's safe area with an optional
// trailing view and an optional second line under it.
@interface SGStoreTitleView : UIView
@property (nonatomic, strong) UIView *trailing;
@property (nonatomic, strong) UIView *below;
@property (nonatomic, readonly) UILabel *label;
- (instancetype)initWithTable:(UITableView *)table title:(NSString *)title large:(BOOL)large;
- (CGFloat)height;
@end

// The row of kind chips at the top of the store list: one picked, each with its count when there is
// one, scrolling sideways and bringing the picked chip into view the first time it lays out.
@interface SGStoreKindChips : UIScrollView
@property (nonatomic) NSInteger picked;
@property (nonatomic, copy) NSDictionary<NSNumber *, NSNumber *> *counts;
@property (nonatomic, copy) void (^tapped)(NSInteger kind);
@property (nonatomic) CGFloat side;
- (instancetype)initWithKinds:(NSArray<NSNumber *> *)kinds picked:(NSInteger)picked;
@end
