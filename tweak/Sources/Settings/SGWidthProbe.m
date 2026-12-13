#import "SGWidthProbe.h"

NSNotificationName const SGWindowWidthDidChangeNotification = @"SGWindowWidthDidChangeNotification";

// The layout class and width last seen, and when the class last crossed between phone and pad.
static NSInteger sgLayoutClass, sgLayoutWidth;
static CFTimeInterval sgClassChangedAt;

@implementation SGWidthProbe {
    BOOL _seen, _posting;
}

+ (NSInteger)layoutClass {
    return sgLayoutClass;
}

// 0 is the phone layout, 1 a regular width under 1000pt and 2 a regular one above: the store's
// column counts come from this.
static NSInteger layoutClassFor(UITraitCollection *traits, CGFloat width) {
    if (traits.horizontalSizeClass != UIUserInterfaceSizeClassRegular) return 0;
    return width >= 1000 ? 2 : 1;
}

- (void)check {
    UIWindow *window = self.window;
    if (!window) return;
    NSInteger cls = layoutClassFor(window.traitCollection, window.bounds.size.width);
    NSInteger points = (NSInteger)window.bounds.size.width;
    if (_seen && cls == sgLayoutClass && points == sgLayoutWidth) return;
    if (_seen && (cls == 0) != (sgLayoutClass == 0)) sgClassChangedAt = CACurrentMediaTime();
    NSInteger was = sgLayoutClass;
    _seen = YES;
    sgLayoutClass = cls;
    sgLayoutWidth = points;
    if (_posting) return;
    _posting = YES;
    __weak SGWidthProbe *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        SGWidthProbe *strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf->_posting = NO;
        UIWindow *window = strongSelf.window;
        if (!window) return;
        [NSNotificationCenter.defaultCenter postNotificationName:SGWindowWidthDidChangeNotification
                                                        object:window
                                                      userInfo:@{@"was": @(was), @"now": @(sgLayoutClass), @"points": @(sgLayoutWidth)}];
    });
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self check];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previous {
    [super traitCollectionDidChange:previous];
    [self check];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self check];
}

@end
