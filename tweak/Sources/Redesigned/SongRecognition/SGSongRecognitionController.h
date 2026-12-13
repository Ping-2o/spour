// The song recognition screen: the orb listens, Shazam names what it hears, and the match brings the
// cover, the title and the lyrics timed to the recording. It is the redesign's, opened from Mod
// Settings > Player > Song Recognition.
#import <UIKit/UIKit.h>

@interface SGSongRecognitionController : UIViewController
// Runs when the screen closes the whole way (the history list's Close All, or a dismiss).
@property (nonatomic, copy) void (^closeAll)(void);
@property (nonatomic, readonly) BOOL cameBack;
// `source` is the view the orb morphs out of, the settings row's own; it may be nil.
- (instancetype)initWithSource:(UIView *)source;
@end
