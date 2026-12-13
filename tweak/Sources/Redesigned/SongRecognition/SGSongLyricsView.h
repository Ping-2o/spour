// The lyrics under the orb: one label a line, the line being sung lit, the list easing to it. It is
// the plain one; the redesign's karaoke view can take its place when it is asked for.
#import <UIKit/UIKit.h>

@protocol SGSongLyricsShowing <NSObject>
- (void)setLines:(NSArray<NSString *> *)lines starts:(NSArray<NSNumber *> *)starts;
- (void)setPosition:(double)position animated:(BOOL)animated;
@end

@interface SGSongLyricsView : UIView <SGSongLyricsShowing>
- (UIFont *)lineFont;
- (void)setNote:(NSString *)note;
@end
