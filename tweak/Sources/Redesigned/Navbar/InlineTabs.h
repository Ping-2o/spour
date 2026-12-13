// The redesign's tab bar as a controller: Spotify's own bar stays hidden under the mod's own
// (SGRCustomBar, Bar.h), and this reads Spotify's row to know what to mirror and what to pass a tap
// on to. Ported from Chroma's SGRInlineTabs, SGRInlineHost and SGRInlinePage
// (01-core-dylib-members.md).
#import <UIKit/UIKit.h>

@class SGRCustomBar;

// The container of a UITabBarController inside a plain view: the controller's view is sized to it.
@interface SGRInlineHost : UIView
@property (nonatomic, strong) UITabBarController *tabs;
@end

// The page the inline tabs live on: a host, and a profile button in the navigation bar.
@interface SGRInlinePage : UIViewController
@property (nonatomic, readonly) UIButton *profileButton;
@end

// The controller that stands over Spotify's bar: it reads Spotify's items as `sources`, keeps the
// mod's own bar over them and passes a picked tab on. `separate` gives the last tab its own island,
// `minimized` is the contracted bar, `hasTrack` puts the mini player capsule in the row.
@interface SGRInlineTabs : UITabBarController
@property (nonatomic, weak) UIView *stockBar;
@property (nonatomic, copy) NSArray<UIView *> *sources;
@property (nonatomic) BOOL separate;
@property (nonatomic, strong) id accessory;
@property (nonatomic) BOOL holding;
@property (nonatomic) BOOL hasTrack;
@property (nonatomic, readonly, getter=isMinimized) BOOL minimized;
@property (nonatomic, readonly) SGRCustomBar *custom;
@property (nonatomic) BOOL touchedLead;
@property (nonatomic) BOOL leadRedirected;
@property (nonatomic) NSUInteger glyphRetries;
@property (nonatomic) BOOL glyphRetryQueued;
@end
