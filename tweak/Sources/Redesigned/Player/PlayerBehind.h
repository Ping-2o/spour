// The sheet behind the artwork: what the cover is made of, and the switches that decide how it is
// drawn. Opened from the Adjust player page.
//
//     SGRBehindSwitch          a title and a switch
//     SGRBehindLink            a title, a value and a chevron
//     SGRBehindModes           the three modes the sheet shows, one picked
//     SGRBehindArtworkSwitches the artwork's switches and the shader link
//     SGRBehindSheet           the sheet itself, over the player
//
// The switches store the player keys that already exist for them (artwork animated, full screen,
// full screen cover). The shader link is a value only: the shader picker belongs to another area.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Redesigned/Kit/SGRCoverKit.h"

@interface SGRBehindSwitch : UIView
@property (nonatomic, readonly) BOOL on;
@property (nonatomic, copy) void (^flipped)(BOOL on);
- (instancetype)initWithTitle:(NSString *)title flipped:(void (^)(BOOL on))flipped;
- (void)setOn:(BOOL)on;
@end

@interface SGRBehindLink : UIControl
- (instancetype)initWithTitle:(NSString *)title;
- (void)setValue:(NSString *)value;
@end

@interface SGRBehindModes : UIView
@property (nonatomic, copy) void (^picked)(NSInteger index);
- (void)select:(NSInteger)index;
@end

@interface SGRBehindArtworkSwitches : UIStackView
@property (nonatomic, copy) void (^openShaders)(void);
@property (nonatomic, copy) NSString *pick;
@property (nonatomic, readonly) BOOL coverFull;
- (void)refresh;
@end

@interface SGRBehindSheet : UIViewController
- (instancetype)initWithItem:(SGRCoverItem *)item;
@end

// Builds the item from what is playing and presents the sheet over the top of the app.
void SGRBehindPresent(void);
