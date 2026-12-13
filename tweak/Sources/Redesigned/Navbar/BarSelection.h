// The selected tab's lens on the redesign's bar: a rounded glass pill that sits under the lit tab
// and springs after it when the selection, a press or a drag moves it. Ported from Chroma's
// SGRBarSelection (01-core-dylib-members.md); the spring is its own, a damped harmonic oscillator
// stepped by a display link, since the dumps carry the ivars (x, vx, tx, damping, response) and
// not the code.
#import <UIKit/UIKit.h>

@interface SGRBarSelection : NSObject
@property (nonatomic, readonly) UIView *selectedRow;
@property (nonatomic, readonly) UIView *stage;
@property (nonatomic, readonly) UIView *lens;
// Whether the lens is moving or held, so the bar can wait for it before a second morph.
@property (nonatomic, readonly) BOOL busy;

// The lens goes into `bar`, clipped by `content`; `tabRow` is the row the tabs sit in, which the
// selected tab is read from.
+ (instancetype)selectionInBar:(UIView *)bar content:(UIView *)content tabRow:(UIView *)tabRow;

- (void)setShown:(BOOL)shown;
- (void)setBackdrop:(double)backdrop;
- (void)veilTo:(CGSize)size;
- (void)lensSize:(CGSize)size center:(CGPoint)center;
- (void)lensSize:(CGSize)size;
- (void)lensAt:(CGRect)frame;
- (void)lensTo:(CGRect)frame;
- (void)restAt:(CGRect)frame;
- (void)restAt:(CGRect)frame from:(CGRect)from;
- (void)rideTo:(CGRect)frame;
- (void)yield;
- (void)tick:(CADisplayLink *)link;
- (void)driveTo:(double)x damping:(double)damping response:(double)response;
- (void)linkOn:(BOOL)on;
- (void)magnify:(BOOL)magnify;
- (void)pressAt:(CGRect)frame lifted:(BOOL)lifted jump:(BOOL)jump;
- (void)followX:(double)x lo:(double)lo hi:(double)hi;
- (void)releaseTo:(CGRect)frame;
- (void)unliftTo:(CGRect)frame move:(unsigned long long)move;
- (void)drop;
- (void)settled;
@end
