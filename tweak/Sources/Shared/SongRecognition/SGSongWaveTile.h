// A recording's waveform as filled bars around the middle, the part already played lit and the rest
// dim. levels are 0...1; progress is 0...1 of the width.
#import <UIKit/UIKit.h>

@interface SGSongWaveTile : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *levels;
@property (nonatomic) double progress;
@end
