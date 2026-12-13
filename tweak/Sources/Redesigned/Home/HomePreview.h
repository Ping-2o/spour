// The Home settings preview: a small drawing of Home as the redesign lays it out, so a switch's effect
// can be seen without leaving Mod Settings. Chroma's SGRHomePreviewCard sits on SGRSettingsPreview,
// which spour does not have; SGRHomePreviewBase here is the smallest local stand-in (a titled card with
// a feed area), kept in Redesigned/Home rather than the Kit because only Home uses it.
//
// The cards are drawn, not Spotify's: a shelf is a row of tinted plates with a heading, and the ambient
// card is SGRHomeAmbientCardView, the same soft gradient and play glyph Home's ambient card has.
#import <UIKit/UIKit.h>

@interface SGRHomePreviewBase : UIView
@property (nonatomic, readonly) UIView *feed;
- (void)show:(NSString *)name;
@end

// The ambient card on Home: a soft gradient, a caption and a play glyph. Tapping it runs `opened`.
@interface SGRHomeAmbientCardView : UIControl
@property (nonatomic, copy) void (^opened)(void);
- (void)refresh;
@end

@interface SGRHomePreviewCard : SGRHomePreviewBase
+ (CGFloat)heightForWidth:(CGFloat)width;
- (void)layoutFeed:(BOOL)animated;
@end
