// Small pieces of the settings shell: a token whose lifetime marks a palette entry in use, a footer
// that opens a link, and a slider with a neutral mark it snaps to. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

// Chroma keeps a live count of these as its palette hands out entries; a token is held for as long
// as the entry it stands for is used, and the count is what tells the palette one is free.
@interface SGPaletteToken : NSObject
@end

// A footer line that opens its URL when tapped.
@interface SGLinkFooter : UIView
@property (nonatomic, copy) NSString *url;
- (instancetype)initWithURL:(NSString *)url text:(NSString *)text;
- (void)tapped;
@end

// A slider that marks a neutral value (0 dB, no offset) and pulls to it as the thumb comes near,
// with a tick of feedback as it lands and VoiceOver steps sized by `spokenStep`.
@interface SGNeutralSlider : UISlider
@property (nonatomic) double neutral;
@property (nonatomic) double snapShare;   // how much of the range counts as near, 0...1
@property (nonatomic) float spokenStep;
- (BOOL)hasNeutral;
- (BOOL)dotUnderTrack;
- (void)showNeutral;
- (BOOL)nearNeutral:(float)value;
@end
