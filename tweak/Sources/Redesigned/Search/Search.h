// The Search redesign: Spotify's Search tab and its results, restyled from the Kit, with the ambient
// colour of the top result behind it, a top result card, suggestion chips, an inline completion, a lens
// in place of the filter chips and the recent searches.
//
//     SearchSections.x  an allow list of the Browse page's cells: the category cards stay; the watch feed
//                       carousels, promos and any new kind collapse, and the cards below move up by the
//                       spacing the collapsed ones leave
//     SearchPage.x      the Browse page's header the way Home has it, and the page's layout pass
//     SearchCards.x     each category card as Liquid Glass tinted by its own colour
//     SearchViews.x     the Search tab and the result pages: the ambient behind them, the filter chips as
//                       a lens, the top result's card and the field's completion
//     SearchState.m     SGRSearchState, SGRSearchAmbient and SGRSearchGlowView: the colour behind Search,
//                       read from the top result's artwork on a background queue
//     SearchTopCard.m   SGRTopCard: the top result as one big card
//     SearchSuggest.m   SGRSuggestChip(s): what to type next, under the field
//     SearchFilter.m    SGRFilterLens/Segment/Scroll: the filter chips as one lens
//     SearchCompletion.m SGRCompletionView: the rest of a query in the field, accepted with the arrow
//     SearchRecents.m   SGRRecentsClear and the stored recent searches
//     SearchTakenOut.m  SGRSearchTakenOut: views taken out of Spotify's tree with the ties that held them
//     SearchPreviewCard.m the page as a settings preview
//     SearchSettings.m  the Search page of Mod Settings
//
// Every hook installs only while Redesigned UI is on (SGRedesignedUI), and each feature of the redesign
// is read through SGRSearchOn, so a switch that is off leaves Spotify's own view where it is.
// Threading: main thread only, except reading a colour off an image, which SGRSearchState does on a
// background queue and hands back on the main one.
#import <UIKit/UIKit.h>

// The redesign's Search switches. Unset reads on (Core/SGPrefs.h SGEnabled), so the redesign arrives whole.
#define SGRKeySearchResults          @"spotifyglass.redesign.search.results"
#define SGRKeySearchAmbient          @"spotifyglass.redesign.search.ambient"
#define SGRKeySearchTopCard          @"spotifyglass.redesign.search.topCard"
#define SGRKeySearchInlineCompletion @"spotifyglass.redesign.search.inlineCompletion"
#define SGRKeySearchLensFilter       @"spotifyglass.redesign.search.lensFilter"
#define SGRKeySearchRecents          @"spotifyglass.redesign.search.recents"
#define SGRKeySearchAddButton        @"spotifyglass.redesign.search.addButton"
#define SGRKeySearchHighlight        @"spotifyglass.redesign.search.highlight"
#define SGRKeySearchGap              @"spotifyglass.redesign.search.gap"
#define SGRKeySearchShowVideos       @"spotifyglass.redesign.search.showVideos"
#define SGRKeySearchDetach           @"spotifyglass.redesign.search.detach"
#define SGRKeySearchSuggestions      @"spotifyglass.redesign.search.suggestions"

// The recent searches, oldest last: an array of dictionaries with "query", "title" and "uri".
#define SGRKeySearchRecentsData @"spotifyglass.redesign.search.recentSearches"
// What it was called before it took the redesign prefix; the search views move it over.
#define SGRKeySearchRecentsDataWas @"spotifyglass.search.recents"

// The page's list (trees/clean/search/01.txt:24).
extern NSString *const SGRSearchListIdentifier;

// SearchSections.x: measures how far the cards sit below the top of the list because of the sections
// collapsed above them, and moves every cell of the list up by that much.
void SGRSearchCloseGap(UICollectionView *list);

// A switch of the redesign's Search, with the master switch over it: off when "Redesigned search
// results" is off, whatever the feature's own switch says.
BOOL SGRSearchOn(NSString *key);

// The stored recent searches, and what writes them. `uri` and `title` may be nil for a bare query.
NSArray<NSDictionary *> *SGRSearchRecentEntries(void);
void SGRSearchRememberQuery(NSString *query, NSString *title, NSString *uri);
void SGRSearchForgetRecents(void);

#pragma mark - state and ambient

// One radial colour, drawn as a CAGradientLayer.
@interface SGRSearchGlowView : UIView
@end

// The colour behind Search: a base and three radial glows, crossfaded when the top result changes.
@interface SGRSearchAmbient : UIView
@property (nonatomic, readonly) UIView *base;
@property (nonatomic, readonly) NSArray<SGRSearchGlowView *> *glows;
@property (nonatomic) NSUInteger front;
@property (nonatomic, readonly) BOOL lit;
- (void)showPage:(UIColor *)page glow:(UIColor *)glow;
@end

// The ambient's owner: it reads the top result's artwork off the main thread and keeps the ambient's
// colours while Search is on screen. One per Search view, kept by that view.
@interface SGRSearchState : NSObject
@property (nonatomic, weak) UIView *container;
@property (nonatomic, strong) SGRSearchAmbient *ambient;
@property (nonatomic, strong) UIImage *applied;
@property (nonatomic, strong) UIColor *page;
@property (nonatomic, strong) UIColor *glow;
@property (nonatomic) BOOL glowShown;
@property (nonatomic) BOOL scheduled;
@property (nonatomic) NSUInteger noneStreak;
@property (nonatomic) NSUInteger pending;
+ (instancetype)stateIn:(UIView *)container;
// Reads `image` off the main thread; the same image again is a no-op.
- (void)applyImage:(UIImage *)image;
- (void)layoutIn:(UIView *)container;
@end

// The first artwork of the top result on the page, if there is one: a large image view before the
// list's second section. nil until the results have arrived.
UIImage *SGRSearchTopImage(UIView *root);

#pragma mark - the pieces

// The top result as one card: its picture, title, subtitle and a disc that plays it.
@interface SGRTopCard : UIControl
@property (nonatomic, readonly) UIImageView *picture;
@property (nonatomic, readonly) UIControl *disc;
- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle typed:(NSString *)typed kind:(NSInteger)kind image:(UIImage *)image;
- (void)refreshColorAnimated:(BOOL)animated;
@end

@interface SGRSuggestChip : UIControl
@property (nonatomic, copy) NSString *suggestion;
- (instancetype)initWithText:(NSString *)text typed:(NSString *)typed;
@end

@interface SGRSuggestChips : UIScrollView
@property (nonatomic, copy) NSArray<NSString *> *texts;
@property (nonatomic, copy) NSString *typed;
@property (nonatomic, copy) void (^onPick)(NSString *suggestion);
- (void)show:(NSArray<NSString *> *)texts typed:(NSString *)typed;
@end

@interface SGRFilterScroll : UIScrollView
@end

@interface SGRFilterSegment : UIControl
@property (nonatomic, copy) NSString *kindID;
@property (nonatomic, readonly) UILabel *label;
@end

// The filter chips as one lens: the kinds in a scroll, a thumb that slides under the picked one.
@interface SGRFilterLens : UIView
@property (nonatomic, copy) void (^onPick)(NSString *kindID);
- (void)setKinds:(NSArray<NSDictionary *> *)kinds selectedID:(NSString *)selectedID width:(CGFloat)width;
@end

// The rest of the query, drawn after what was typed, with a button that accepts it.
@interface SGRCompletionView : UIView
@property (nonatomic, readonly) UILabel *label;
@property (nonatomic, readonly) UIControl *button;
@property (nonatomic, copy) void (^accept)(void);
// Where the completion starts, past the typed text and the field's own inset.
@property (nonatomic) CGFloat textInset;
@end

// The recent searches' clear button.
@interface SGRRecentsClear : UIButton
@end

// The views taken out of Spotify's tree, and the constraints that held them, so they can go back.
@interface SGRSearchTakenOut : NSObject
@property (nonatomic, copy) NSArray<UIView *> *views;
@property (nonatomic, copy) NSArray<NSLayoutConstraint *> *ties;
+ (instancetype)takenOut:(NSArray<UIView *> *)views ties:(NSArray<NSLayoutConstraint *> *)ties;
- (void)restore;
@end

// The Search page as a settings preview.
@interface SGRSearchPreviewCard : UIView
- (void)show:(BOOL)categories;
- (void)switched:(id)sender;
- (void)point:(UIGestureRecognizer *)gesture;
@end

UIViewController *SGRSearchSettingsPage(void);
