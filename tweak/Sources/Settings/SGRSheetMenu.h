// The sheet-menu's models: a row, the request that opened it, the session a menu runs in, and the
// takeover that watches a presented sheet come up. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

@interface SGRSheetRow : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, strong) NSIndexPath *indexPath;
@property (nonatomic) BOOL disabled;
@end

@interface SGRSheetMenuRequest : NSObject
@property (nonatomic, strong) SGRSheetRow *row;
@property (nonatomic, copy) NSArray *keys;
@property (nonatomic) CFTimeInterval at;
@property (nonatomic) BOOL readOnly;
@end

@interface SGRSheetMenuSession : NSObject
@property (nonatomic, weak) UIView *anchor;
@property (nonatomic, copy) NSArray<SGRSheetRow *> *rows;
@property (nonatomic, copy) NSArray *keys;
@property (nonatomic, strong) id item;
@property (nonatomic, strong) UIView *more;
@property (nonatomic, copy) id (^moreForItem)(id item);
@property (nonatomic) BOOL closed;
@property (nonatomic) BOOL ran;
@property (nonatomic, copy) void (^pick)(SGRSheetRow *row);
@end

// Watches a presented sheet while it comes up, so the menu behind it is replaced once the sheet has
// rows of its own. Its poll timer dies with it.
@interface SGRSheetMenuTakeover : NSObject
@property (nonatomic, strong) UIViewController *menu;
@property (nonatomic, strong) UIViewController *sheet;
@property (nonatomic, strong) SGRSheetMenuRequest *request;
@property (nonatomic) BOOL hasRows;
@property (nonatomic) BOOL complete;
@property (nonatomic) BOOL fired;
@property (nonatomic) BOOL revealed;
@property (nonatomic) BOOL finished;
@property (nonatomic) BOOL finishing;
@property (nonatomic, strong) NSTimer *poll;
@property (nonatomic) NSInteger readCount;
@property (nonatomic) CFTimeInterval readAt;
@end
