#import "Core/SGCore.h"
#import "HomeKeys.h"
#import "HomeFriday.h"

// Chroma matches the word Friday, not a song or artist called "Friday": its pattern is "\\bfriday\\b"
// (Chroma 0x1cb0c8) and it looks under SectionHeadingHome (0x1cb138).
static BOOL fridayWord(NSString *text) {
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ pattern = [NSRegularExpression regularExpressionWithPattern:@"\\bfriday\\b" options:NSRegularExpressionCaseInsensitive error:nil]; });
    return [pattern firstMatchInString:text options:0 range:NSMakeRange(0, text.length)] != nil;
}

static BOOL underHeading(UIView *view) {
    for (UIView *v = view; v; v = v.superview) {
        NSString *name = NSStringFromClass(v.class);
        if ([name containsString:@"SectionHeading"] || [name containsString:@"HeadingElement"]) return YES;
    }
    return NO;
}

@implementation SGRHomeFridayState

- (BOOL)isFriday:(UIView *)cell {
    if (!SGFlag(SGRHomeHideFriday, NO)) {
        _collapsed = NO;
        return NO;
    }
    __block UILabel *named = nil, *heading = nil;
    SGForEachView(cell, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)v;
        if (!label.text.length || label.hidden || label.alpha == 0) return;
        _searches++;
        if (!fridayWord(label.text)) return;
        if (!named) named = label;
        if (!heading && underHeading(v)) heading = label;
    });
    if (!named) {
        _pending = YES;
        if (_heading) _rechecks++;
        return NO;
    }
    _pending = NO;
    _heading = heading ?: named;
    _collapsed = YES;
    return YES;
}

@end
