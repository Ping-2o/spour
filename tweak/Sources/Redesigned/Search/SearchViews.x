// Search redesign: the Search tab and its result pages.
//
// The ambient (SearchState.m) is installed behind the Search view and follows the top result's
// artwork. The filter chips become one lens (SearchFilter.m) when the page has at least two of them;
// until then Spotify's own chips stay. A chip is a glass capsule, and the playlist search field is a
// glass capsule too. Every part is behind its own switch of SearchSettings.m.
//
// The pages are Spotify's Swift views, so what is found is by class name and nothing is assumed past
// what is there: a page without chips, or without an artwork, is left as Spotify draws it.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Search.h"

static char kLensKey, kLensChipsKey, kGlassKey, kFieldGlassKey;

static UIView *firstOfClass(UIView *root, NSString *className) {
    Class cls = NSClassFromString(className);
    if (!cls || !root) return nil;
    if ([root isKindOfClass:cls]) return root;
    for (UIView *sub in root.subviews) {
        UIView *found = firstOfClass(sub, className);
        if (found) return found;
    }
    return nil;
}

static void allOfClass(UIView *root, NSString *className, NSMutableArray<UIView *> *into) {
    Class cls = NSClassFromString(className);
    if (!cls || !root) return;
    if ([root isKindOfClass:cls]) [into addObject:root];
    for (UIView *sub in root.subviews) allOfClass(sub, className, into);
}

static NSString *labelText(UIView *view) {
    UILabel *label = (UILabel *)firstOfClass(view, @"UILabel");
    return label.text.length ? label.text : nil;
}

#pragma mark - suggestions under the field

static char kChipsKey;

static void updateSuggestions(UIView *root) {
    SGRSuggestChips *chips = objc_getAssociatedObject(root, &kChipsKey);
    if (!SGRSearchOn(SGRKeySearchSuggestions)) {
        chips.hidden = YES;
        return;
    }
    UITextField *field = (UITextField *)firstOfClass(root, @"UITextField");
    NSString *typed = field.text;
    if (!field.isFirstResponder || !typed.length) {
        chips.hidden = YES;
        return;
    }
    NSMutableArray<NSString *> *matches = [NSMutableArray array];
    for (NSDictionary *entry in SGRSearchRecentEntries()) {
        NSString *query = entry[@"query"];
        if (query.length && query.length > typed.length && [query.lowercaseString hasPrefix:typed.lowercaseString]) [matches addObject:query];
        if (matches.count == 6) break;
    }
    if (!matches.count) {
        chips.hidden = YES;
        return;
    }
    if (!chips) {
        chips = [[SGRSuggestChips alloc] initWithFrame:CGRectZero];
        objc_setAssociatedObject(root, &kChipsKey, chips, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [root addSubview:chips];
    }
    CGRect fieldFrame = [field convertRect:field.bounds toView:root];
    CGFloat y = CGRectGetMaxY(fieldFrame) + SGRGrid;
    chips.frame = CGRectMake(0, y, root.bounds.size.width, 32);
    chips.hidden = NO;
    chips.onPick = ^(NSString *suggestion) {
        field.text = suggestion;
        [field sendActionsForControlEvents:UIControlEventEditingChanged];
    };
    [chips show:matches typed:typed];
}

#pragma mark - the completion in the field

static char kCompletionKey;

static void updateCompletion(UIView *root) {
    SGRCompletionView *completion = objc_getAssociatedObject(root, &kCompletionKey);
    if (!SGRSearchOn(SGRKeySearchInlineCompletion)) {
        completion.hidden = YES;
        return;
    }
    UITextField *field = (UITextField *)firstOfClass(root, @"UITextField");
    NSString *typed = field.text;
    if (!field.isFirstResponder || !typed.length) {
        completion.hidden = YES;
        return;
    }
    NSString *candidate = nil;
    for (NSDictionary *entry in SGRSearchRecentEntries()) {
        NSString *query = entry[@"query"];
        if (query.length > typed.length && [query.lowercaseString hasPrefix:typed.lowercaseString]) {
            candidate = query;
            break;
        }
    }
    if (!candidate) {
        completion.hidden = YES;
        return;
    }
    if (!completion) {
        completion = [SGRCompletionView new];
        objc_setAssociatedObject(root, &kCompletionKey, completion, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (completion.superview != field.superview) [field.superview addSubview:completion];
    completion.frame = field.frame;
    completion.hidden = NO;
    completion.label.text = [candidate substringFromIndex:typed.length];
    UIFont *font = field.font ?: [UIFont systemFontOfSize:17];
    CGFloat typedWidth = [typed sizeWithAttributes:@{NSFontAttributeName: font}].width;
    completion.textInset = 8 + typedWidth + 1;
    completion.accept = ^{
        field.text = candidate;
        [field sendActionsForControlEvents:UIControlEventEditingChanged];
    };
    [completion setNeedsLayout];
}

#pragma mark - ambient

static void updateAmbient(UIView *view) {
    if (!view || !SGRSearchOn(SGRKeySearchAmbient)) return;
    // A walk of the page on every layout pass is not worth it: the top result changes far less often
    // than the page lays out, so only every sixth pass looks for its artwork.
    static NSUInteger passes;
    if (passes++ % 6 != 0) return;
    SGRSearchState *state = [SGRSearchState stateIn:view];
    [state layoutIn:view];
    if (!SGRSearchOn(SGRKeySearchHighlight)) return;
    UIImage *image = SGRSearchTopImage(view);
    if (image) [state applyImage:image];
}

#pragma mark - the chips as one lens

static void installLens(UIViewController *controller) {
    if (!SGRSearchOn(SGRKeySearchLensFilter)) return;
    UIView *root = controller.viewIfLoaded;
    if (!root) return;
    NSMutableArray<UIView *> *chips = [NSMutableArray array];
    allOfClass(root, @"_TtC28EncoreConsumerMobile_BaseKit14FilterChipView", chips);
    if (chips.count < 2) return;

    SGRFilterLens *lens = objc_getAssociatedObject(controller, &kLensKey);
    if (!lens) {
        lens = [SGRFilterLens new];
        [root addSubview:lens];
        objc_setAssociatedObject(controller, &kLensKey, lens, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    objc_setAssociatedObject(controller, &kLensChipsKey, chips, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

    NSMutableArray<NSDictionary *> *kinds = [NSMutableArray array];
    NSString *selectedID = nil;
    CGRect extent = CGRectNull;
    for (UIView *chip in chips) {
        NSString *title = labelText(chip);
        if (!title) continue;
        [kinds addObject:@{@"id": title, @"title": title}];
        if (!selectedID && [chip isKindOfClass:UIControl.class] && ((UIControl *)chip).selected) selectedID = title;
        CGRect frame = [chip convertRect:chip.bounds toView:root];
        extent = CGRectIsNull(extent) ? frame : CGRectUnion(extent, frame);
        chip.alpha = 0;
        chip.userInteractionEnabled = NO;
    }
    if (kinds.count < 2 || CGRectIsNull(extent)) return;
    lens.frame = CGRectMake(CGRectGetMinX(extent), CGRectGetMinY(extent), MAX(CGRectGetWidth(extent), 1), MAX(CGRectGetHeight(extent), 36));
    lens.onPick = ^(NSString *kindID) {
        NSArray<UIView *> *current = objc_getAssociatedObject(controller, &kLensChipsKey);
        for (UIView *chip in current) {
            if ([labelText(chip) isEqualToString:kindID] && [chip isKindOfClass:UIControl.class]) {
                [(UIControl *)chip sendActionsForControlEvents:UIControlEventTouchUpInside];
                break;
            }
        }
    };
    [lens setKinds:kinds selectedID:selectedID ?: kinds.firstObject[@"id"] width:lens.bounds.size.width];
}

#pragma mark - the field

static void styleField(UIView *root, const void *key) {
    UITextField *field = (UITextField *)firstOfClass(root, @"UITextField");
    if (!field) return;
    field.backgroundColor = UIColor.clearColor;
    field.layer.cornerRadius = CGRectGetHeight(field.bounds) / 2;
    field.layer.cornerCurve = kCACornerCurveContinuous;
    SGRGlassCapsuleInside(field, key, field.bounds.size, NO);
}

#pragma mark - hooks

%hook _TtC18Search_FeatureImpl10SearchView
- (void)layoutSubviews {
    %orig;
    UIView *view = (UIView *)self;
    updateAmbient(view);
    updateSuggestions(view);
    updateCompletion(view);
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    %orig;
    updateAmbient((UIView *)self);
}
%end

%hook _TtC18Search_FeatureImpl35SearchUIContainerViewControllerImpl
- (void)viewDidLayoutSubviews {
    %orig;
    updateAmbient(((UIViewController *)self).viewIfLoaded);
}
%end

%hook _TtC18Search_FeatureImpl22MainSERPViewController
- (void)viewDidLayoutSubviews {
    %orig;
    updateAmbient(((UIViewController *)self).viewIfLoaded);
}
%end

%hook _TtC18Search_FeatureImpl32SearchViewSwitcherViewController
- (void)viewDidLoad {
    %orig;
    if (!SGRSearchOn(SGRKeySearchDetach)) return;
    ((UIViewController *)self).view.accessibilityIdentifier = @"Search.ViewSwitcher";
}
%end

%hook _TtC18Search_FeatureImpl24FilterSERPViewController
- (void)viewDidLayoutSubviews {
    %orig;
    installLens((UIViewController *)self);
}
%end

static BOOL insideSearch(UIView *view) {
    for (UIView *walk = view; walk; walk = walk.superview) {
        if ([NSStringFromClass(walk.class) containsString:@"Search"]) return YES;
        if ([walk.accessibilityIdentifier containsString:@"Search"]) return YES;
    }
    return NO;
}

%hook _TtC28EncoreConsumerMobile_BaseKit14FilterChipView
- (void)layoutSubviews {
    %orig;
    if (!SGRSearchOn(SGRKeySearchLensFilter)) return;
    UIView *chip = (UIView *)self;
    if (chip.alpha == 0 || !insideSearch(chip)) return;
    chip.backgroundColor = UIColor.clearColor;
    chip.layer.cornerRadius = CGRectGetHeight(chip.bounds) / 2;
    chip.layer.cornerCurve = kCACornerCurveContinuous;
    SGRGlassCapsuleInside(chip, &kGlassKey, chip.bounds.size, ((UIControl *)chip).isSelected);
}
%end

%hook _TtC35ListUXPlatform_FreeTierPlaylistImpl23FTPSearchViewController
- (void)viewWillLayoutSubviews {
    %orig;
    if (!SGRSearchOn(SGRKeySearchResults)) return;
    styleField(((UIViewController *)self).viewIfLoaded, &kFieldGlassKey);
}
%end

%hook _TtC18Search_FeatureImpl25RecentsSERPViewController
- (void)viewDidLayoutSubviews {
    %orig;
    if (!SGRSearchOn(SGRKeySearchRecents) || !SGRSearchRecentEntries().count) return;
    UIViewController *page = (UIViewController *)self;
    if (page.navigationItem.rightBarButtonItem) return;
    SGRRecentsClear *clear = [[SGRRecentsClear alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
    page.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithCustomView:clear];
}
%end

%ctor {
    SGMigrateKey(SGRKeySearchRecentsDataWas, SGRKeySearchRecentsData);
    if (!SGRedesignedUI()) return;
    %init;
    SGRequireClasses(@[
        @"_TtC18Search_FeatureImpl10SearchView",
        @"_TtC18Search_FeatureImpl35SearchUIContainerViewControllerImpl",
        @"_TtC18Search_FeatureImpl22MainSERPViewController",
        @"_TtC18Search_FeatureImpl32SearchViewSwitcherViewController",
        @"_TtC18Search_FeatureImpl24FilterSERPViewController",
        @"_TtC18Search_FeatureImpl25RecentsSERPViewController",
        @"_TtC28EncoreConsumerMobile_BaseKit14FilterChipView",
        @"_TtC35ListUXPlatform_FreeTierPlaylistImpl23FTPSearchViewController",
    ]);
}
