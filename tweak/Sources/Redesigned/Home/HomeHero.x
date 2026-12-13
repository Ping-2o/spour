// Home redesign: the Top picks shelf becomes the hero. Every shelf of Home is a
// Home_CarouselKit.TouchCancellingCollectionView; when one belongs to the section named by
// topPicksSection(s) (default "toppicks"), the shared SGRHomeHero is put over it at the same frame and
// fed its visible cards, and the shelf itself is left in the tree at alpha 0: it keeps laying out, so
// its cards keep arriving, but it is not seen. The section keeps Spotify's height, so no cell of the
// list is resized here.
//
// The section is named by SGRHomeSectionReader (HomeReader.h), the same read HomeSections.x uses, so
// the key matches the one the settings row stores. A cell reused for another section detaches the hero
// and gives the shelf its alpha back.
//
// This is the part that needs a device: that the shelf's frame is the one the hero should take, that
// its superview does not clip, and that hiding the shelf leaves its cards laid out.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Home.h"
#import "HomeKeys.h"
#import "HomeReader.h"
#import "HomeHero.h"

static char kHeroKey, kShelfAlphaKey;

static UICollectionViewCell *sectionCellOf(UIView *view) {
    for (UIView *v = view.superview; v; v = v.superview) {
        if ([v isKindOfClass:UICollectionViewCell.class]) return (UICollectionViewCell *)v;
    }
    return nil;
}

static void detach(UIView *shelf) {
    SGRHomeHero *hero = objc_getAssociatedObject(shelf, &kHeroKey);
    if (hero) [hero removeFromSuperview];
    objc_setAssociatedObject(shelf, &kHeroKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    NSNumber *alpha = objc_getAssociatedObject(shelf, &kShelfAlphaKey);
    if (alpha) shelf.alpha = alpha.doubleValue;
    objc_setAssociatedObject(shelf, &kShelfAlphaKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static void place(UIView *shelf) {
    if (![SGRHomeHero enabled]) return;
    UICollectionViewCell *cell = sectionCellOf(shelf);
    SGRHomeSectionInfo *info = cell ? [SGRHomeSectionReader read:cell] : nil;
    if (!info) return;
    NSString *wanted = [SGRHomeHero shelfKey];
    if (![info.key isEqualToString:wanted]) {
        detach(shelf);
        return;
    }

    SGRHomeHero *hero = objc_getAssociatedObject(shelf, &kHeroKey);
    if (!hero) {
        hero = [SGRHomeHero shared];
        objc_setAssociatedObject(shelf, &kHeroKey, hero, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        objc_setAssociatedObject(shelf, &kShelfAlphaKey, @(shelf.alpha), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        static dispatch_once_t once;
        dispatch_once(&once, ^{ SGLog(@"redesign home: Top picks hero over the %@ shelf", info.key); });
    }
    [hero showShelf:shelf named:info.key];
    UIView *host = shelf.superview;
    if (!host) return;
    if (hero.superview != host) [host insertSubview:hero aboveSubview:shelf];
    CGRect frame = [host convertRect:shelf.bounds fromView:shelf];
    if (!CGRectEqualToRect(hero.frame, frame)) hero.frame = frame;
    if (shelf.alpha != 0) shelf.alpha = 0;
}

%hook _TtC16Home_CarouselKit29TouchCancellingCollectionView
- (void)layoutSubviews {
    %orig;
    place((UIView *)self);
}

- (void)didMoveToWindow {
    %orig;
    if (!((UIView *)self).window) detach((UIView *)self);
}
%end

%ctor {
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[@"_TtC16Home_CarouselKit29TouchCancellingCollectionView"]);
}
