// The mixer's small controls, the redesign's own: a volume slider, the level segments, a round
// button with a glyph, the music/ambient side switch and a scene chip.
//
// Every one is a UIControl that draws itself on plain layers (glass only inside the round button,
// through the Kit), so it reads the same on the black sheet as over the player. Values are clamped
// and reported through a block; the accessibility traits make each one adjustable by VoiceOver.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGRAmbientSlider : UIControl
@property (nonatomic) float value;   // 0...1
@property (nonatomic, readonly, getter=isDragging) BOOL dragging;
@property (nonatomic, copy) void (^onChange)(float value);
@end

@interface SGRAmbientSegments : UIControl
@property (nonatomic, copy) NSArray<NSString *> *items;
@property (nonatomic) NSInteger picked;
@property (nonatomic, copy) void (^onPick)(NSInteger index);
- (void)setPicked:(NSInteger)picked animated:(BOOL)animated;
@end

@interface SGRAmbientRound : UIControl
@property (nonatomic, readonly) UIImageView *glyph;
@property (nonatomic, readonly) NSString *caption;
@property (nonatomic, readonly) UIView *disc;
@property (nonatomic) BOOL lit;
@property (nonatomic, copy) void (^onTap)(void);
- (instancetype)initWithSide:(CGFloat)side symbol:(NSString *)symbol size:(CGFloat)size caption:(NSString *)caption;
- (void)setSymbol:(NSString *)symbol;
@end

@interface SGRAmbientSideSwitch : UIControl
@property (nonatomic) NSInteger side;   // 0 ambient, 1 music
// Called when a side is picked.
@property (nonatomic, copy) void (^picked)(NSInteger side);
- (void)refresh;
@end

@interface SGRAmbientChip : UIControl
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) UIView *fill;
@property (nonatomic) NSInteger index;
@property (nonatomic, weak) UIView *strip;   // the scroll it sits in, which lays it out
@property (nonatomic, copy) void (^onTap)(void);
@end
