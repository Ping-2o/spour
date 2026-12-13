// Chroma's SGRLabelSeen (01-core-dylib-members.md): what one label last showed - its text, its font
// and its top - and whether that has already been counted, so a layout pass can skip a label it has
// seen unchanged. It is a property holder with no behaviour of its own.
#import <UIKit/UIKit.h>

@interface SGRLabelSeen : NSObject
@property (nonatomic, weak) UILabel *label;
@property (nonatomic) BOOL counted;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic) double top;
@end
