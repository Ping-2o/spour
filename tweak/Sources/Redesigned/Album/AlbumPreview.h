// Album redesign: the two previews for the Albums page of Mod Settings -- the small album page the
// choices draw themselves on, and its track list. spour's SGModPage has no preview row yet, so they
// are built and compiled here but not on a page; the album page's own hooks do not use them either.
//
// Chroma's SGRAlbumPreviewCard builds on the Kit's SGRSettingsPreview; spour's Kit has no such base
// (its settings pages draw their previews themselves), so the card here is a plain UIView with the
// same members and the same job: one small album page, its sections switched on and off, scrolled to
// the part a choice changed. What it does not have is the base's page scaffolding, which the album
// page's own hooks do not use either.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

// The mock track list: as many rows as a real album has, a number, a title and the artists under it,
// so the "Track numbers" and "Album artist on every track" choices show what they do.
@interface SGRAlbumPreviewTrackList : UIView
@property (nonatomic) BOOL counts;    // show each row's play count
@property (nonatomic) BOOL numbers;   // show each row's number
- (CGFloat)rowAt:(NSUInteger)index hidingArtists:(BOOL)hide;
- (CGFloat)heightHidingArtists:(BOOL)hide;
- (void)placeHidingArtists:(BOOL)hide;
@end

// The album page preview. `style` is the header style index the page stores (SGRKeyAlbumHeaderStyle).
@interface SGRAlbumPreviewCard : UIView
- (instancetype)initFrom:(NSInteger)style;
- (UIView *)makeHero;
- (NSInteger)coverStyle;
- (void)showCoverStyle;
- (void)putDiscOn:(UIView *)cover animated:(BOOL)animated;
- (void)askForDisc;
- (void)askForLogo;
- (void)layoutText;
- (void)placeCreatorIn:(CGRect)rect leading:(BOOL)leading;
- (CGFloat)placeHeader:(BOOL)beside style:(NSInteger)style;
- (void)placeLogoLeading:(BOOL)leading;
- (void)dressPlay:(CGRect)rect roundPlay:(BOOL)round;
- (void)showPlay:(CGRect)rect roundPlay:(BOOL)round fill:(UIColor *)fill content:(UIColor *)content;
- (void)addParts;
- (void)addPart:(NSInteger)kind view:(UIView *)view key:(NSString *)key;
- (BOOL)leaving:(id)part;
- (BOOL)sectionOff:(id)part;
- (void)holdLeaving:(id)part;
- (UIView *)partFor:(id)part;
- (void)showPartFor:(id)part;
- (CGRect)ringRectFor:(id)part;
- (void)ringSoonFor:(id)part;
- (void)layoutPage:(BOOL)animated;
- (UIView *)ownLine;
- (UIView *)notes;
- (UIView *)moreBy;
- (UIView *)videos;
- (UIView *)concerts;
- (UIView *)merch;
- (UIView *)youMightLike;
- (UIView *)copyright;
- (void)firstShown;
- (void)showPageColor:(UIColor *)color;
- (void)conditionsChanged;
- (BOOL)motionWanted;
- (BOOL)appleMotionWanted;
- (void)updateMotion;
- (void)updateDrift;
- (void)updateClip;
- (void)setPinnedPaused:(BOOL)paused;
@end
