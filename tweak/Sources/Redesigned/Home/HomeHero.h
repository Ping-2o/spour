// The redesign's Top picks hero: one Home shelf shown as a carousel of large cards, with the shelf's
// cover colour painted behind it. It stands where Chroma's SGRHomeHero does, rebuilt from the member
// dump (01-core-dylib-members.md: `SGRHomeHero`, `SGRHomePick`, `SGRHomePickCell`, `SGRHomePickShade`,
// `SGRHomeStandIn`): the same pick model, a shade under each card's words, a cell that shows a cover and
// its mirror, and a hero that reads a shelf, keeps the last one while the next loads, and follows the
// centred card.
//
// The hero is fed a shelf, not the feed model: `showShelf:named:` takes the UICollectionView a Home
// section already laid out and reads its visible cards (cover, title, artist) into picks. HomeHero.x
// finds that shelf by its section key (SGRHomeSectionReader) and puts the hero over it.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

// One card of the shelf, read: what its words say and the picture it shows.
@interface SGRHomePick : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *label;   // the identity a pick is de-duplicated by
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic) BOOL standIn;
- (BOOL)isEqual:(id)object;
@end

// What the hero shows before a shelf has sent anything: a label, a title, a subtitle and the colour its
// card stands on.
@interface SGRHomeStandIn : NSObject
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, strong) UIImage *mirror;
@property (nonatomic, strong) UIColor *color;
@end

// The gradient under a pick's words, a CAGradientLayer rather than a drawn view.
@interface SGRHomePickShade : UIView
@end

// A pick's card: the cover, its mirror over it, the shade, the words on glass.
@interface SGRHomePickCell : UICollectionViewCell
@property (nonatomic, readonly) UIImageView *cover;
@property (nonatomic, readonly) UIImageView *mirror;
@property (nonatomic, readonly) UILabel *title;
@property (nonatomic, readonly) UILabel *subtitle;
@property (nonatomic, readonly) UIColor *plate;
@property (nonatomic, copy) NSString *card;
@property (nonatomic, copy) NSString *motionKey;
- (void)setPlate:(UIColor *)plate tinted:(BOOL)tinted animated:(BOOL)animated;
- (void)setMirrorImage:(UIImage *)image animated:(BOOL)animated;
- (void)showPlaceholder;
@end

@interface SGRHomeHero : UIView <UICollectionViewDataSource, UICollectionViewDelegate, UIScrollViewDelegate>
@property (class, nonatomic, readonly) SGRHomeHero *shared;
@property (nonatomic, readonly, copy) NSString *shelfName;
@property (nonatomic, readonly) BOOL shelfIsLoading;

// The height the hero wants at a width: the card's aspect plus its margins.
+ (CGFloat)heightForWidth:(CGFloat)width;

// Reads `shelf` (a UICollectionView of cards) into picks, named by its section key.
- (void)showShelf:(UIView *)shelf named:(NSString *)name;
- (void)refresh;
- (void)refreshSoon;

// The placeholders shown while the shelf has no cards, and clearing them once it has.
- (NSArray<SGRHomeStandIn *> *)standIns;
- (void)takeStandIns;

// Whether Top picks is switched on, and which shelf feeds it: the first name in topPicksSections, else
// topPicksSection, else "toppicks".
+ (BOOL)enabled;
+ (NSString *)shelfKey;
@end
