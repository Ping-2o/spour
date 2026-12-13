// The Apple Music style hero over a library page: the cover in a card, the disc tucked beside it, the
// tall artwork that grows out of the card, and the photo that fades in behind it. Ported from Chroma's
// SGRAppleHero (01-core-dylib-members.md): the geometry and the public shape are kept, while the
// photo motion is a still image here (spour has no AVPlayer source for it), so playMotion: and its
// helpers only move the still.
#import <UIKit/UIKit.h>

@interface SGRAppleHero : UIView
@property (nonatomic, strong) UIImage *cover;
@property (nonatomic, strong) id tall;
@property (nonatomic) BOOL tallGrows;
@property (nonatomic) CGFloat tallFadeFrom;
@property (nonatomic) CGFloat tallFootExtra;
@property (nonatomic, strong) UIImage *photo;
@property (nonatomic) CGPoint photoFocus;
@property (nonatomic, copy) void (^seen)(void);
@property (nonatomic) BOOL photoAtOnce;
@property (nonatomic) CGFloat titleTop;
@property (nonatomic) CGFloat limit;
@property (nonatomic) CGFloat cardAboveTitle;
@property (nonatomic) CGRect cardLeading;
@property (nonatomic, strong) UIView *disc;
@property (nonatomic) CGFloat discTuck;
@property (nonatomic) CGFloat topReach;
@property (nonatomic, strong) UIColor *pageColor;
@property (nonatomic) BOOL motionInView;
@property (nonatomic) BOOL motionHeld;
@property (nonatomic, copy) void (^pictureShown)(void);
@property (nonatomic, copy) void (^shown)(void);

@property (nonatomic, readonly) CGFloat heroWidth;
@property (nonatomic, readonly) CGFloat heroScale;
@property (nonatomic, readonly) CGRect cardBesideDisc;
@property (nonatomic, readonly) CGFloat tuckMove;
@property (nonatomic, readonly) CGRect cardFrame;
@property (nonatomic, readonly) CGRect discFrame;
@property (nonatomic, readonly) CGRect centredCard;
@property (nonatomic, readonly) id shownTall;
@property (nonatomic, readonly) CGRect tallFrame;
@property (nonatomic, readonly) CGFloat tallFadeTop;
@property (nonatomic, readonly) CGFloat pictureFoot;
@property (nonatomic, readonly) BOOL showsPicture;
@property (nonatomic, readonly) BOOL showsMotion;
@property (nonatomic, readonly) BOOL motionPending;
@property (nonatomic, readonly) UIColor *fadeColor;

- (void)setDisc:(UIView *)disc animated:(BOOL)animated;
- (void)showMode:(BOOL)tall;
- (void)fadeIn:(BOOL)animated;
- (void)dissolve:(id)sender;
- (void)growFromCard;
- (void)tell;
- (void)paintColors;
- (void)drawMirrorIfNeeded;
- (void)drawPhotoIfNeeded;
- (void)showDrawn:(id)view of:(id)other generation:(NSUInteger)generation;
- (void)pageSourceFor:(id)page done:(void (^)(id source))done;
- (id)sourceFor:(id)item read:(BOOL)read;
- (void)playMotion:(id)motion;
- (void)attachMotion:(id)motion looper:(id)looper;
- (void)stopMotion;
- (void)placeMotion;
- (void)makeMotionHost;
- (void)fadeOutPhotoStill;
- (void)setMotionInView:(BOOL)inView;
- (void)setMotionHeld:(BOOL)held;
- (void)updateMotionSoon;
- (void)updateMotion;
@end
