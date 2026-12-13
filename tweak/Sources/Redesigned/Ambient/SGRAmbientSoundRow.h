// One sound in the mixer's list: its name, a slider for how loud it is, and a small switch that
// takes it out or puts it back. A locked sound (not downloaded, or not in this build) dims and
// answers neither.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Redesigned/Ambient/SGRAmbientControls.h"

@interface SGRAmbientSoundRow : UIView
@property (nonatomic, copy) NSString *soundID;
@property (nonatomic, readonly) SGRAmbientSlider *slider;
@property (nonatomic, readonly) UIView *toggle;
@property (nonatomic, readonly) UILabel *name;
@property (nonatomic, readonly) NSString *percent;
@property (nonatomic) BOOL on;
@property (nonatomic) BOOL locked;
@property (nonatomic, copy) void (^onToggle)(BOOL on);
@property (nonatomic, copy) void (^onSlide)(float value);
- (instancetype)initWithName:(NSString *)name symbol:(NSString *)symbol;
@end
