// The AutoMix preview: the two songs meeting, drawn from the settings (length, style), with the beat
// marks, the outgoing and incoming curves and the labels. It draws; it plays nothing.
#import <UIKit/UIKit.h>

@interface SGAutoMixPreview : UIView
@property (nonatomic, strong, readonly) UIView *card;
@property (nonatomic, strong, readonly) UIView *clip;
@property (nonatomic, strong, readonly) UIView *lens;
@property (nonatomic, copy, readonly) NSArray<NSNumber *> *marks;
@property (nonatomic, strong, readonly) UILabel *title;
@property (nonatomic, strong, readonly) UILabel *subtitle;
@property (nonatomic, readonly) NSInteger shown;
- (void)refresh;
- (void)show:(BOOL)shown;
@end
