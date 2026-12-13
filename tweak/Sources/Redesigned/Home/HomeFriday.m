#import "Core/SGCore.h"
#import "HomeKeys.h"
#import "HomeFriday.h"

@implementation SGRHomeFridayState

- (BOOL)isFriday:(UIView *)cell {
    if (!SGFlag(SGRHomeHideFriday, NO)) {
        _collapsed = NO;
        return NO;
    }
    __block UILabel *named = nil;
    SGForEachView(cell, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)v;
        if (!label.text.length || label.hidden || label.alpha == 0) return;
        _searches++;
        if (!named && [label.text rangeOfString:@"Friday" options:NSCaseInsensitiveSearch].location != NSNotFound) named = label;
    });
    if (!named) {
        _pending = YES;
        if (_heading) _rechecks++;
        return NO;
    }
    _pending = NO;
    _heading = named;
    _collapsed = YES;
    return YES;
}

@end
