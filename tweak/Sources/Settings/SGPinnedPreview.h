// A card pinned over the top of a table, keeping a live preview of what the page changes in sight: it
// rides the table's scroll, fades out at its lower edge, and clamps between a compact and a full
// height. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

@interface SGPinnedPreview : UIView
@property (nonatomic, readonly) UIView *card;
@property (nonatomic, readonly) double full;
@property (nonatomic, readonly) double compact;
@property (nonatomic, readonly) double radius;
@property (nonatomic, readonly) double focus;
@property (nonatomic, readonly) BOOL covered;
@property (nonatomic, readonly) BOOL paused;
@property (nonatomic, readonly) double shownHeight;
- (instancetype)initWithTable:(UITableView *)table card:(UIView *)card full:(double)full compact:(double)compact;
- (void)pin;
- (void)unpin;
- (void)setFocus:(double)focus;
- (void)setRadius:(double)radius;
- (void)setCovered:(BOOL)covered;
- (CGFloat)fittedHeight;
- (void)takeHeight:(double)height;
@end
