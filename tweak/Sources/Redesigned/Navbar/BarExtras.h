// The smaller pieces of the redesign's tab bar, ported from Chroma's own classes
// (01-core-dylib-members.md): the hint that nudges a row, the lens that imitates the system bar's,
// the cover without glass, the capsule's press, the marquee's fade, the editor's op, the titles
// watch, the shader's preview, and the two models that only hold something (Connect items, a
// corner button).
#import <UIKit/UIKit.h>
#import "Bar.h"
#import "BarModel.h"
#import "Shared/Player/PlayerState.h"

// The tabs seen in a Connect row, weakly held, with a count each. A model with no methods of its
// own in the dump: it only holds, so it is marked a pure helper.
@interface SGRBarConnectSeen : NSObject
@property (nonatomic, strong) NSPointerArray *items;
@property (nonatomic, strong) NSMutableArray<NSNumber *> *counts;
@end

// The owner of the bar's corner button, so the button can be reached again without being found
// in the tree. A pure helper.
@interface SGRBarCornerOwner : NSObject
@property (nonatomic, strong) UIView *button;
@end

// A hint that rides a view: it follows a pull, never past its own edge, and springs back when let
// go, or when the pull has been still long enough.
@interface SGRBarHint : NSObject
- (instancetype)initWithView:(UIView *)view;
- (void)track:(double)pull about:(CGPoint)point;
- (void)letGoWhenStill:(void (^)(void))completion;
- (void)letGo;
@end

// A lens that imitates the system bar's selection: a snapshot of the tab row in a rounded window,
// with the selected tab's place cut out, following a press and a drag. `SGRLens` does not exist in
// spour, so the lens is a plain view.
@interface SGRBarImitationLens : NSObject
@property (nonatomic, readonly) UIView *view;
@property (nonatomic, readonly) UIView *row;
@property (nonatomic, readonly) BOOL busy;
- (instancetype)initInBar:(UIView *)bar over:(UIView *)over tabRow:(UIView *)tabRow;
- (void)cutHole:(CGSize)size;
- (void)place:(CGPoint)point size:(CGSize)size dragged:(BOOL)dragged;
- (void)magnify:(BOOL)magnify;
- (void)downAt:(CGRect)frame;
- (void)followX:(double)x lo:(double)lo hi:(double)hi;
- (void)upTo:(CGRect)frame;
@end

// A cover image view with no glass behind it, kept current as the song changes.
@interface SGRBareCoverView : UIImageView
- (void)songChanged;
@end

// A press on the capsule: down and up, without ever claiming the touch.
@interface SGRCapsulePressWatcher : UIGestureRecognizer
@property (nonatomic, copy) void (^pressed)(BOOL down);
@end

// A horizontal fade for a marquee: clear at the edges, opaque in the middle.
@interface SGRMarqueeFade : UIView
@end

// One edit of the bar, with the signature a drag compares between passes.
@interface SGRBarEditOp : NSObject
@property (nonatomic, readonly) NSInteger kind;
@property (nonatomic, readonly) NSString *ref;
@property (nonatomic, readonly) BOOL after;
@property (nonatomic) NSInteger edge;
@property (nonatomic) NSInteger value;
@property (nonatomic) NSInteger denial;
@property (nonatomic, readonly) NSString *signature;
+ (instancetype)op:(NSInteger)kind ref:(NSString *)ref after:(BOOL)after;
@end

// Sent when the player's titles change, for the bar's marquee.
extern NSNotificationName const SGRBarTitlesDidChangeNotification;

// Watches the player state for the bar's titles. It holds nothing, so it only passes the report on
// as a notification; register it with SGAddPlayerStateObserver.
@interface SGRBarTitlesWatch : NSObject <SGPlayerStateObserver>
- (void)playerDidReport:(id)report;
@end

// A shader drawn in a little canvas, for a shader store's row.
@interface SGRBarShaderPreview : UIView
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic) BOOL paused;
@property (nonatomic, readonly) BOOL ready;
@property (nonatomic, copy) void (^becameReady)(void);
@end
