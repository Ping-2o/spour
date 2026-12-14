// Private UIKit the SDK does not declare.
#import <UIKit/UIKit.h>
#import <malloc/malloc.h>
#import <objc/runtime.h>

// The object stored in `ivar` of `object`, or nil. A Swift class can keep an enum, a struct or a
// scalar in an ivar the Objective-C runtime describes with no type at all, and retaining those bits
// crashes in the Swift runtime: SPTEncoreIconView's "icon" once handed swift_retain the packed pair
// (3, 14). So the ivar is read as raw bytes first (no ARC retain), its encoding must say object, and
// the pointer must be an aligned heap pointer to an instance of `expected` (when one is given)
// before it becomes a reference at all. An empty encoding is never an object.
static inline id SGCheckedObjectIvar(id object, Ivar ivar, Class expected) {
    if (!object || !ivar) return nil;
    const char *type = ivar_getTypeEncoding(ivar);
    if (!type || type[0] != '@') return nil;
    ptrdiff_t offset = ivar_getOffset(ivar);
    if (offset <= 0) return nil;
    uintptr_t raw = 0;
    memcpy(&raw, (const uint8_t *)(__bridge void *)object + offset, sizeof raw);
    if (!raw || (raw & 0x7) || raw < 0x100000000ULL) return nil;
    if (!malloc_zone_from_ptr((void *)raw)) return nil;
    __unsafe_unretained id value = (__bridge id)(void *)raw;
    if (!object_getClass(value)) return nil;
    if (expected && ![value isKindOfClass:expected]) return nil;
    return value;
}

@interface UIView (SGPrivate)
- (NSString *)recursiveDescription;
@end

@interface UIViewController (SGPrivate)
- (NSString *)_printHierarchy;
@end
