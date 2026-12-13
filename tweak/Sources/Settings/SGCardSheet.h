// A card that comes up over everything: a backdrop, a rounded card with an optional hero, an eyebrow,
// a heading, body text, a list, an accessory, a note, and an action, a secondary action and a dismiss.
// It can be dragged down to go. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

@interface SGCardSheet : UIViewController
@property (nonatomic, strong) UIColor *color;         // the action button and the accent
@property (nonatomic, strong) UIView *hero;           // drawn across the top of the card
@property (nonatomic, copy) NSString *eyebrow;
@property (nonatomic, copy) NSString *heading;
@property (nonatomic, copy) NSString *body;
@property (nonatomic, strong) UIView *list;           // rows, from listView
@property (nonatomic, strong) UIView *accessory;
@property (nonatomic) BOOL plain;                     // no backdrop tint, a flat card
@property (nonatomic, copy) NSString *note;
@property (nonatomic, copy) NSString *actionTitle;
@property (nonatomic, copy) NSString *actionSymbol;
@property (nonatomic, copy) NSString *dismissTitle;
@property (nonatomic, copy) NSString *secondaryTitle;
@property (nonatomic, copy) void (^secondary)(void);
@property (nonatomic, copy) void (^action)(void);
@property (nonatomic, copy) void (^appeared)(void);
@property (nonatomic, copy) void (^dismissed)(void);
@property (nonatomic, readonly) BOOL showing;

- (void)present;
- (CGFloat)cardRadius;
- (UIView *)listView;   // the container to put rows in
@end
