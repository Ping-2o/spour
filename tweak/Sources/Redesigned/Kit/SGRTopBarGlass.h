// The glass of a page's top bar: the circle behind one of its controls and the capsule under a
// bar-shaped one (a search field, a filter chip, a pill). Built on Kit/SGRGlass.h, so it is the same
// material as the rest of the redesign's glass -- UIGlassEffect on iOS 26, a dark thin blur before it,
// the solid fill under Reduce Transparency -- and it takes the style, tint and touch of Appearance
// with it. There is no glass of its own here.
//
// A bar's controls are Spotify's own: the shape goes inside them (SGRGlassInside) and takes no
// touches, so their actions, state and accessibility stay Spotify's. The control's own opaque paint
// is taken off so the material shows through, and its corners are rounded to the shape. The shape is
// kept per control, so calling this on every layout pass is cheap and a control that moves or
// resizes keeps one shape rather than gaining another.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

// Glass behind `control`, a top bar's icon button or avatar: a circle SGRGlassCircleSize across (its
// own size when that is smaller than a button, so a 32pt avatar still gets the 44pt circle), centred
// in it. nil when the control has no size yet.
UIView *SGRTopBarGlassButton(UIView *control);

// Glass under `control`, a top bar's field, chip or pill: a capsule of its whole bounds. `prominent`
// lays the brighter film inside it, as the action row's leading control does. nil when the control
// has no size yet.
UIView *SGRTopBarGlassBar(UIView *control, BOOL prominent);

// Each control of `controls` as a button (SGRTopBarGlassButton), skipping nil and any control too
// small for a shape. The shapes made are returned, in the controls' order.
NSArray<UIView *> *SGRTopBarGlassButtons(NSArray<UIView *> *controls);
