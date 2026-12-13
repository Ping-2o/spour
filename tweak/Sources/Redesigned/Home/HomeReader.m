#import "Core/SGCore.h"
#import "HomeReader.h"

@implementation SGRHomeSectionInfo
@end

static NSString *simpleName(Class cls) {
    NSString *name = NSStringFromClass(cls);
    NSRange dot = [name rangeOfString:@"." options:NSBackwardsSearch];
    return dot.location == NSNotFound ? name : [name substringFromIndex:dot.location + 1];
}

// The section's root: content -> ElementContentView -> HomeStructure -> ElementView -> root.
static UIView *rootOf(UIView *view) {
    UIView *content = [view isKindOfClass:UICollectionViewCell.class] ? ((UICollectionViewCell *)view).contentView : view;
    UIView *structure = content.subviews.firstObject;
    return structure.subviews.firstObject;
}

static BOOL visible(UIView *view, UIView *root) {
    for (UIView *v = view; v && v != root; v = v.superview) {
        if (v.hidden || v.alpha == 0) return NO;
    }
    return YES;
}

@implementation SGRHomeSectionReader

+ (SGRHomeSectionInfo *)read:(UIView *)cell {
    UIView *root = rootOf(cell);
    if (!root) return nil;
    SGRHomeSectionInfo *info = [SGRHomeSectionInfo new];
    info.kind = simpleName(root.class);
    info.sectionID = root.accessibilityIdentifier ?: @"";

    __block UILabel *title = nil;
    __block UILabel *smallest = nil;
    SGForEachView(cell, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)v;
        if (!label.text.length || !visible(label, cell)) return;
        if (!title || label.font.pointSize > title.font.pointSize) title = label;
        if (!smallest || label.font.pointSize < smallest.font.pointSize) smallest = label;
    });
    info.title = title.text;
    info.artist = smallest != title ? smallest.text : nil;

    info.key = info.sectionID.length ? [self keyOfSectionID:info.sectionID] : [self keyOfSectionID:info.title];
    return info;
}

+ (NSString *)keyOfSectionID:(NSString *)sectionID {
    if (!sectionID.length) return @"";
    NSString *lower = sectionID.lowercaseString;
    if ([lower hasPrefix:@"section."]) lower = [lower substringFromIndex:@"section.".length];
    NSMutableString *key = [NSMutableString string];
    for (NSUInteger i = 0; i < lower.length; i++) {
        unichar c = [lower characterAtIndex:i];
        if ((c >= 'a' && c <= 'z') || (c >= '0' && c <= '9')) [key appendFormat:@"%C", c];
    }
    return key;
}

+ (NSString *)artistOfCard:(UIView *)card {
    __block UILabel *artist = nil;
    SGForEachView(card, ^(UIView *v) {
        if (![v isKindOfClass:UILabel.class]) return;
        UILabel *label = (UILabel *)v;
        if (!label.text.length || !visible(label, card)) return;
        if (!artist || label.font.pointSize < artist.font.pointSize) artist = label;
    });
    return artist.text;
}

@end
