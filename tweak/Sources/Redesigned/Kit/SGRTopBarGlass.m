// The top bar's glass (SGRTopBarGlass.h), through the Kit's own SGRGlass shapes.
#import "Core/SGCore.h"
#import "SGRTopBarGlass.h"
#import "SGRGlass.h"
#import "SGRTokens.h"

static char kButtonGlassKey, kBarGlassKey;

// The control's own paint goes so the material is what shows; it keeps drawing its glyph.
static void prepare(UIView *control) {
    if (control.backgroundColor && ![control.backgroundColor isEqual:UIColor.clearColor]) control.backgroundColor = UIColor.clearColor;
    control.layer.cornerCurve = kCACornerCurveContinuous;
}

UIView *SGRTopBarGlassButton(UIView *control) {
    if (!control) return nil;
    CGSize size = control.bounds.size;
    CGFloat smallest = MIN(size.width, size.height);
    if (smallest < 16) return nil;
    // A bar's button is the 44pt glass circle even when UIKit draws it smaller: the avatar is 32pt
    // across inside it. A truly small control (a 24pt badge) keeps its own size instead.
    CGFloat side = smallest >= 28 ? SGRGlassCircleSize : smallest;
    prepare(control);
    control.layer.cornerRadius = side / 2;
    return SGRGlassInside(control, &kButtonGlassKey, side);
}

UIView *SGRTopBarGlassBar(UIView *control, BOOL prominent) {
    if (!control) return nil;
    CGSize size = control.bounds.size;
    if (size.width < 24 || size.height < 16) return nil;
    prepare(control);
    control.layer.cornerRadius = size.height / 2;
    return SGRGlassCapsuleInside(control, &kBarGlassKey, size, prominent);
}

NSArray<UIView *> *SGRTopBarGlassButtons(NSArray<UIView *> *controls) {
    NSMutableArray<UIView *> *shapes = [NSMutableArray arrayWithCapacity:controls.count];
    for (UIView *control in controls) {
        UIView *shape = SGRTopBarGlassButton(control);
        if (shape) [shapes addObject:shape];
    }
    return shapes;
}
