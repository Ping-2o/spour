#import "SGPreviewStack.h"

@implementation SGRSettingsPreviewStack {
    UIView *_page;
    CGFloat _top;
    NSMutableArray<UIView *> *_parts;
    NSMutableArray<CGFloat (^)(void)> *_heights;
}

- (instancetype)initWithPage:(UIView *)page top:(CGFloat)top {
    if (!(self = [super init])) return nil;
    _page = page;
    _top = top;
    _parts = [NSMutableArray array];
    _heights = [NSMutableArray array];
    return self;
}

- (void)setTop:(CGFloat)top {
    _top = top;
}

- (void)addPart:(UIView *)part height:(CGFloat (^)(void))height {
    [_parts addObject:part];
    [_heights addObject:[height copy]];
    [_page addSubview:part];
}

// The parts' heights are read first, so the focus's own top is known before the page is moved: the
// page goes far enough to show it, but never past the bottom of the stack. Everything the layout
// changes happens in one animation block, with `also` inside it.
- (void)layoutFocus:(UIView *)focus rest:(CGFloat)rest shown:(CGFloat)shown animated:(BOOL)animated also:(void (^)(void))also {
    NSUInteger count = _parts.count;
    NSMutableArray<NSNumber *> *heights = [NSMutableArray arrayWithCapacity:count];
    NSMutableArray<NSNumber *> *shownParts = [NSMutableArray arrayWithCapacity:count];
    CGFloat top = _top, focusTop = -1;
    for (NSUInteger i = 0; i < count; i++) {
        CGFloat height = _heights[i]();
        UIView *part = _parts[i];
        if (part == focus) focusTop = top;
        [heights addObject:@(height)];
        [shownParts addObject:@(height > 0)];
        top += MAX(height, 0);
    }
    CGFloat offset = MAX(rest - shown, 0);
    if (focusTop >= 0) {
        CGFloat target = MAX(offset, top - shown);
        target = MIN(focusTop, target);
        offset = MAX(offset, target);
    }

    NSArray<UIView *> *parts = [_parts copy];
    void (^apply)(void) = ^{
        [parts enumerateObjectsUsingBlock:^(UIView *part, NSUInteger i, BOOL *stop) {
            CGFloat height = heights[i].doubleValue;
            CGRect frame = part.frame;
            frame.size.height = height;
            part.frame = frame;
            part.alpha = shownParts[i].boolValue ? 1 : 0;
        }];
        self->_page.transform = CGAffineTransformMakeTranslation(0, -offset);
        if (also) also();
    };
    if (!animated) {
        apply();
        return;
    }
    [UIView animateWithDuration:0.7 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0
                        options:UIViewAnimationOptionAllowUserInteraction animations:apply completion:nil];
}

@end
