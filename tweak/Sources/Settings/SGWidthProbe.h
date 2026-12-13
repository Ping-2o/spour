// Watches the window's width and size classes and posts when the layout class they add up to
// changes, so the store can rebuild its columns once. Ported from Chroma's settings shell.
#import <UIKit/UIKit.h>

// userInfo: "was" and "now" (the classes), "points" (the width).
extern NSNotificationName const SGWindowWidthDidChangeNotification;

@interface SGWidthProbe : UIView
// The port's stand-in for Chroma's file-private cached class: 0 phone, 1 regular, 2 large regular.
+ (NSInteger)layoutClass;
@end
