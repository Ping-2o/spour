// The parts of Sing's stem mixer (SGRStemMixerView): one fader per stem with its cap and LED meter,
// the keys under the faders, the words the mixer reads out, and the pan gesture that keeps a drag on a
// fader from reaching the player behind it. The mixer view itself is not hosted yet: spour's separator
// hands back one vocal stem, so there are no per-stem levels to mix (see 50-sing-port.md).
#import <UIKit/UIKit.h>

// The mixer's copy, in one place: the stem names, the caption above the faders, the text of the well
// that explains a missing model, and the mute, solo and reset keys.
@interface SGRSingMixerText : NSObject
@property (nonatomic, copy) NSArray<NSString *> *names;
@property (nonatomic, copy) NSString *caption;
@property (nonatomic, copy) NSString *subcaption;
@property (nonatomic, copy) NSString *wellTitle;
@property (nonatomic, copy) NSString *wellBody;
@property (nonatomic, copy) NSString *wellSize;
@property (nonatomic, copy) NSString *wellStems;
@property (nonatomic, copy) NSString *mute;
@property (nonatomic, copy) NSString *solo;
@property (nonatomic, copy) NSString *reset;
@end

// A pan that cannot be taken over by the player's own dismiss gesture: a drag that starts on a fader
// belongs to the fader.
@interface SGRSingMixerPan : UIPanGestureRecognizer
@end

// A square key under the faders (mute, solo, reset, download): lit draws its image in the accent,
// unlit in the secondary colour, and `reach` widens its touch area past its bounds.
@interface SGRSingMixerKey : UIControl
@property (nonatomic) BOOL lit;
@property (nonatomic, copy) UIImage *(^imageFor)(BOOL lit);
@property (nonatomic) UIEdgeInsets reach;
- (void)redraw;
@end

// One stem's fader: a vertical slot with 24 LEDs beside it and a cap at the level. Dragging moves the
// value; a double tap returns it to 100 %; VoiceOver adjusts it in steps. `changed` is called with the
// new value as it moves, `grabbed` with YES when a drag begins and NO when it ends.
@interface SGRSingMixerFader : UIView
@property (nonatomic) NSInteger stem;
@property (nonatomic) BOOL compact;     // a narrow strip, for six stems on a phone
@property (nonatomic) BOOL audible;     // the stem is heard (not muted, not silenced by another solo)
@property (nonatomic) BOOL muted;
@property (nonatomic, readonly) BOOL dragging;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, readonly) float value;   // 0...1, 1 is 100 %
@property (nonatomic, copy) void (^changed)(float value);
@property (nonatomic, copy) void (^grabbed)(BOOL grabbed);
- (void)setAccent:(UIColor *)accent;
- (void)setValue:(float)value animated:(BOOL)animated;
- (void)meterPeak:(float)peak live:(BOOL)live dt:(double)dt now:(double)now;
- (void)meterOff;
@end
