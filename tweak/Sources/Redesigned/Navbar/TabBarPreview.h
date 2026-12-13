// A still of the tab bar for the Navbar page: the glass bar with its tabs, the fade under it, and
// the mini player card above. Ported from Chroma's SGRTabBarPreview (01-core-dylib-members.md).
#import <UIKit/UIKit.h>

@interface SGRTabBarPreview : UIView
@property (nonatomic, readonly) BOOL separateShown;
- (void)showStill:(id)still;
- (void)showEntries:(NSArray<NSDictionary *> *)entries animated:(BOOL)animated;
- (CGRect)rectOf:(NSInteger)index;
- (void)ringPart:(NSInteger)part;
@end
