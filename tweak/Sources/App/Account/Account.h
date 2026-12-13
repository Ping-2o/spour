// The account and social pieces, ported from Chroma: the side drawer's rows, header and profile, the
// saved face beside a name, the letter avatar, and the messages carousel the drawer lays over the
// list. Chroma reads the account from chroma.pw; spour keeps it on the iPhone, in
// spotifyglass.account.profile (Shared/Hub/Hub.h), and the drawer's own file,
// spotifyglass-account-drawer.plist.
//
//     Account.m   every class here, and the drawer page that puts them together
//
// The drawer is reached from the avatar the redesigned navbars already show (SGRDrawerOpen).
#import <UIKit/UIKit.h>
#import "Shared/Hub/Hub.h"

#pragma mark - faces and avatars

// A letter, drawn as an image at `size`.
@interface SGRLetterAvatar : NSObject
@property (nonatomic) CGSize size;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, readonly) UIImage *image;
@end

// A face seen beside a name: the image and where it came from.
@interface SGRSavedFace : NSObject
@property (nonatomic, strong) UIImage *face;
@property (nonatomic, copy) NSString *where;
@property (nonatomic, strong) UIImage *cover;
@property (nonatomic) NSTimeInterval asked;
@property (nonatomic) NSTimeInterval shown;
@property (nonatomic) BOOL done;
@property (nonatomic, getter=isLooking) BOOL looking;
@property (nonatomic) NSInteger firstSight;
@end

@interface SGRSavedFaceView : UIImageView
@end

// The profile picture: the saved photo, or a letter, with a disc behind it.
@interface SGRProfileAvatar : UIView
@property (nonatomic, readonly) BOOL showsPicture;
@property (nonatomic, readonly) UIImage *fieldImage;
- (void)followPicture:(UIImage *)picture;
- (void)takePicture:(UIImage *)picture;
- (void)showLetter:(NSString *)letter color:(UIColor *)color textColor:(UIColor *)textColor;
- (void)rememberDisc:(UIView *)disc initial:(UILabel *)initial holder:(UIView *)holder;
- (BOOL)rereadLetterIn:(UIView *)view;
@end

// A count under a profile that opens something.
@interface SGRProfileCountLink : UIControl
@property (nonatomic, readonly) UIView *label;
@end

// A weak view, for the profile pieces that must not keep their host alive.
@interface SGRProfileWeakView : NSObject
@property (nonatomic, weak) UIView *view;
@end

#pragma mark - social

// A picture in the social rows: a letter, or an image, at a size.
@interface SGRSocialPicture : NSObject
@property (nonatomic) CGSize size;
@property (nonatomic, copy) NSString *letter;
@property (nonatomic, strong) UIImage *image;
@end

// The drawer's metrics, while the social rows are laid over it.
@interface SGRSocialState : NSObject
@property (nonatomic) CGFloat margin;
@property (nonatomic) CGFloat cardWidth;
@property (nonatomic, getter=isSuspended) BOOL suspended;
@end

@interface SGRSocialCarousel : NSObject
@property (nonatomic, strong) UIView *list;
@property (nonatomic, strong) NSArray<UIView *> *stands;
@end

@interface SGRSocialRecord : NSObject
@property (nonatomic) NSInteger kind;
@property (nonatomic, strong) UIView *marker;
@property (nonatomic, strong) UIView *carousel;
@property (nonatomic, strong) UIView *overlay;
@property (nonatomic) NSTimeInterval checked;
@end

// The chats and the nudge above them.
@interface SGRSocialRows : NSObject
@property (nonatomic, strong) UIView *header;
@property (nonatomic, strong) UIView *nudge;
@property (nonatomic, strong) NSMutableArray<UIView *> *chats;
@end

// One chat row: its disc, name, last line and count.
@interface SGRSocialChatRow : UIView
- (void)readFrom:(id)source cell:(id)cell margin:(CGFloat)margin isNew:(BOOL)isNew;
@property (nonatomic) BOOL last;
@end

// A friend's tile: the face, a badge and a plus.
@interface SGRSocialFriend : UIView
- (void)readFrom:(id)source kind:(NSInteger)kind;
@property (nonatomic, readonly) UIView *cell;
@property (nonatomic, readonly) NSInteger kind;
@end

// The card laid over the drawer: its title, the compose action and the chats.
@interface SGRSocialMessages : UIView
- (void)takeOff;
- (BOOL)layoutOver:(UIView *)host margin:(CGFloat)margin cardWidth:(CGFloat)cardWidth;
@property (nonatomic, strong) UIView *masked;
@property (nonatomic) BOOL translucent;
@end

#pragma mark - the drawer

// The drawer's card: a surface that can let touches through.
@interface SGRDrawerCard : UIView
@property (nonatomic, getter=isTranslucent) BOOL translucent;
@end

// The drawer's top: the avatar, the name and a subtitle, with a chevron.
@interface SGRDrawerHeader : UIView
@property (nonatomic, strong) UIView *avatar;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, readonly) UIView *chevron;
@end

// One row's description.
@interface SGRDrawerInfo : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *pill;
@property (nonatomic, strong) UIColor *pillFill;
@property (nonatomic, strong) UIColor *pillText;
@property (nonatomic, strong) UIColor *dot;
@property (nonatomic, strong) UIImage *icon;
@end

// The profile at the top of the drawer.
@interface SGRDrawerProfile : UIView
@property (nonatomic, strong) UIView *avatar;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *subtitle;
@end

// One row of the drawer: icon, title, pill, dot, chevron.
@interface SGRDrawerRow : UIControl
@property (nonatomic, getter=isLive) BOOL live;
@property (nonatomic, getter=isLast) BOOL last;
@property (nonatomic, readonly, getter=isPressed) BOOL pressed;
@property (nonatomic, readonly) UIImage *icon;
@property (nonatomic) CGFloat iconSide;
@property (nonatomic) BOOL iconRound;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *pill;
@property (nonatomic, strong) UIColor *pillFill;
@property (nonatomic, strong) UIColor *pillText;
@property (nonatomic, strong) UIColor *dot;
- (void)show:(BOOL)shown;
@end

// A saved account in the drawer: the name, the subtitle, a photo and its avatar.
@interface SGRDrawerSaved : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, strong) UIImage *avatar;
@property (nonatomic) BOOL canAdd;
@property (nonatomic, strong) UIImage *photo;
@end

// Where a drawer row sits: the row, its top and bottom.
@interface SGRDrawerSlot : NSObject
@property (nonatomic, strong) UIView *row;
@property (nonatomic) CGFloat top;
@property (nonatomic) CGFloat bottom;
@end

// The drawer's own list: it places the header, the saved profile's rows and the social card over
// the table Spotify gives it.
@interface SGRDrawerLook : NSObject
- (instancetype)initWithList:(UITableView *)list;
@property (nonatomic, strong) UITableView *list;
@property (nonatomic, readonly) SGRDrawerHeader *drawer;
- (void)close;
- (void)openChroma;
- (void)addAccount;
- (void)ensureViewsIn:(UIView *)host;
- (BOOL)readProfile:(NSDictionary *)profile canAdd:(BOOL)canAdd;
- (void)refresh;
- (void)drawList:(UIView *)list cardWidth:(CGFloat)cardWidth;
@end

// Opens the drawer from `source` (a view on the tab bar or a navbar avatar).
void SGRDrawerOpen(UIView *source);
