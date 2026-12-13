// The way into local files from the redesign's Library: a long press on the header's + offers the
// local files page, its settings and an import, beside whatever Spotify's own + menu does. It adds an
// interaction to the button instead of replacing its action, so Spotify's + still works on a tap.
//
// The classes it opens are in LocalFiles.h/.m; the engine is Shared/LocalFiles.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Settings/SGPageStyle.h"
#import "Shared/LocalFiles/LocalFiles.h"
#import "LocalFiles.h"

static char kMenuKey, kPlusKey, kChipsKey, kClearKey;

static UIView *viewOfClassNamed(UIView *host, NSString *marker) {
    for (UIView *sub in host.subviews)
        if ([NSStringFromClass(sub.class) containsString:marker]) return sub;
    return nil;
}

// The filter chips stay Spotify's unless the Library filter switch is off: then they are taken out of
// sight and kept (SGRLibraryClearChips), so turning the switch back on needs only a restart.
static void clearChips(UIView *page) {
    if (SGEnabled(SGKeyLibraryFilter)) return;
    UIView *header = viewOfClassNamed(page, @"YourLibraryHeaderView");
    UIView *chips = header ? viewOfClassNamed(header, @"YourLibraryHeaderContentFiltersView") : nil;
    if (!chips || objc_getAssociatedObject(header, &kClearKey)) return;
    SGRLibraryClearChips *cleared = [SGRLibraryClearChips new];
    [cleared.views addObject:chips];
    cleared.cells = chips.subviews.count;
    cleared.lastCell = chips.subviews.lastObject;
    objc_setAssociatedObject(header, &kClearKey, cleared, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    chips.alpha = 0;
    chips.hidden = YES;
    (void)kChipsKey;
}

@interface SGRLLibraryMenu : NSObject <UIContextMenuInteractionDelegate>
@end

@implementation SGRLLibraryMenu

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location {
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        UIAction *open = [UIAction actionWithTitle:@"Local files" image:[UIImage systemImageNamed:@"music.note.list"]
                                        identifier:nil handler:^(UIAction *action) {
            SGShowPage(SGTopController(), SGRLLocalFilesPage());
        }];
        UIAction *settings = [UIAction actionWithTitle:@"Local files settings" image:[UIImage systemImageNamed:@"gearshape"]
                                           identifier:nil handler:^(UIAction *action) {
            SGShowPage(SGTopController(), SGRLLocalFilesSettingsPage());
        }];
        UIAction *import = [UIAction actionWithTitle:@"Import songs…" image:[UIImage systemImageNamed:@"square.and.arrow.down"]
                                         identifier:nil handler:^(UIAction *action) {
            SGRLLocalFilesImport(SGTopController(), @"");
        }];
        return [UIMenu menuWithTitle:@"" children:@[ open, settings, import ]];
    }];
}

@end

static void installMenu(UIView *page) {
    UIView *plus = SGRFindByIdentifier(page, @"YourLibraryHeader.plus", &kPlusKey);
    if (!plus || objc_getAssociatedObject(plus, &kMenuKey)) return;
    SGRLLibraryMenu *menu = [SGRLLibraryMenu new];
    objc_setAssociatedObject(plus, &kMenuKey, menu, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [plus addInteraction:[[UIContextMenuInteraction alloc] initWithDelegate:menu]];
}

%hook _TtC28YourLibrary_YourLibraryXImpl15YourLibraryView
- (void)layoutSubviews {
    %orig;
    installMenu((UIView *)self);
    clearChips((UIView *)self);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC28YourLibrary_YourLibraryXImpl15YourLibraryView"]);
}
