// The ⓘ behind a switch: a pair of looks drawn as swatches to pick between, and the popovers that
// hold them or a wall of text. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

// One swatch: a ring over a caption, picked or not. Built by SGInfoChoicesView.
@interface SGInfoChoice : UIControl
@property (nonatomic, strong) UIView *ring;
@property (nonatomic, strong) UILabel *caption;
@property (nonatomic) BOOL picked;
- (instancetype)initWithCaption:(NSString *)caption;
@end

// A row of choices, one picked; `pick` runs with the index of the one tapped.
@interface SGInfoChoicesView : UIStackView
@property (nonatomic, readonly) NSInteger selectedIndex;
- (instancetype)initWithChoices:(NSArray<SGInfoChoice *> *)choices pick:(void (^)(NSInteger index))pick;
- (void)setSelectedIndex:(NSInteger)index animated:(BOOL)animated;
@end

// A popover that centres one view of the caller's in its safe area.
@interface SGInfoPopover : UIViewController
- (instancetype)initWithContent:(UIView *)content;
@end

// A title over a scrollable wall of text, sized to fit a popover.
@interface SGTextPopover : UIViewController
- (instancetype)initWithTitle:(NSString *)title text:(NSString *)text;
@end

// Keeps a popover a popover on every width (Chroma's choice for the ⓘ) and runs a block when it is
// dismissed. Hold it: a popover's delegate is weak.
@interface SGPopoverDelegate : NSObject <UIPopoverPresentationControllerDelegate>
@property (nonatomic, copy) void (^dismissed)(void);
@end
