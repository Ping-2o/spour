// The little message that rides on the bar ("“%@” leaves the tab bar."): a rounded pill over the
// glass that follows the bar, waits its turn and folds a long message to fit. Ported from
// Chroma's SGRMessagePill (01-core-dylib-members.md).
#import <UIKit/UIKit.h>

@interface SGRMessagePill : UIView
@property (nonatomic, readonly) UILabel *label;
// The view it rides on; the follow timer keeps it over that view's top.
@property (nonatomic, weak) UIView *bar;
@property (nonatomic, readonly) BOOL shown;
@property (nonatomic, strong) NSTimer *follow;
// Messages waiting behind the one shown; the pill stays until they are done.
@property (nonatomic) NSUInteger waits;
@property (nonatomic, copy) NSString *foldedText;
@end
