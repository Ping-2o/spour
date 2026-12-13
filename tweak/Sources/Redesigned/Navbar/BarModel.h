// The redesign's tab bar as data: what it shows (SGRBarState), how it is arranged (SGRBarLayout)
// and the capsule's look (SGRCapsuleStyle). Ported from Chroma's SGRBarState, SGRBarLayout and
// SGRCapsuleStyle (01-core-dylib-members.md); every member the dumps name is here, and the parts
// that belong to the deferred canvas editor (artists, gesture actions) are the simple model side.
//
// A state is a list of rows ("islands"), each a list of tab IDs, plus where the capsule sits and
// which mini-player parts it holds. A layout keeps two of them, Expanded and Contracted, and the
// labels, capsule look and gestures shared by both. The layout round-trips through JSON, which is
// what "spotifyglass.redesign.navbar.layout" stores and what the editor drafts.
#import <UIKit/UIKit.h>

// Six is Chroma's own ceiling: its plan structs hold [6] islands and [6] tabs, and its copy says
// "The tab bar holds %ld tabs at most". An enum, so the fixed-size arrays of the plan can use it.
enum {
    SGRBarMaxTabs = 6,
    SGRBarMaxIslands = 6,
};

@interface SGRBarState : NSObject <NSCopying>
// Rows of tab IDs, left to right.
@property (nonatomic, readonly) NSArray<NSArray<NSString *> *> *groups;
// The row the capsule stands in, or -1 when it is not on the bar. A value equal to groups.count is
// a row of the capsule's own under every island.
@property (nonatomic, readonly) NSInteger capsuleSlot;
// The mini player's parts inside the capsule, by name (shuffle, repeat, lyrics, queue, devices...).
@property (nonatomic, readonly) NSArray<NSString *> *parts;
// Which part shows the artist line and which the progress line, or -1.
@property (nonatomic, readonly) NSInteger artist;
@property (nonatomic, readonly) NSInteger progress;
// Every tab, row by row.
@property (nonatomic, readonly) NSArray<NSString *> *tabs;
// Whether the capsule stands in a row with no tabs.
@property (nonatomic, readonly) BOOL capsuleInRow;
@property (nonatomic, readonly) NSUInteger rowCount;

- (instancetype)initWithGroups:(NSArray<NSArray<NSString *> *> *)groups
                   capsuleSlot:(NSInteger)capsuleSlot
                         parts:(NSArray<NSString *> *)parts
                        artist:(NSInteger)artist
                      progress:(NSInteger)progress;

- (BOOL)isCapsuleAtRow:(NSUInteger)row;
// The island in a row, or -1 for a capsule-only row.
- (NSInteger)islandAtRow:(NSUInteger)row;
- (NSUInteger)rowOfIsland:(NSUInteger)island;
// The island a tab is in, or -1.
- (NSInteger)islandOfTab:(NSString *)tabID;
@end

@interface SGRCapsuleStyle : NSObject <NSCopying>
// The capsule's height, its tint and cover choices and whether long titles scroll, plus per-part
// sizes by name.
@property (nonatomic, readonly) NSInteger height;
@property (nonatomic, readonly) NSInteger tint;
@property (nonatomic, readonly) NSInteger cover;
@property (nonatomic, readonly) BOOL marquee;
- (instancetype)initWithHeight:(NSInteger)height
                          tint:(NSInteger)tint
                         cover:(NSInteger)cover
                       marquee:(BOOL)marquee
                         sizes:(NSDictionary<NSString *, NSNumber *> *)sizes;
- (NSInteger)sizeOfPart:(NSInteger)part;
- (instancetype)styleWithHeight:(NSInteger)height;
- (instancetype)styleWithTint:(NSInteger)tint;
- (instancetype)styleWithCover:(NSInteger)cover;
- (instancetype)styleWithMarquee:(BOOL)marquee;
- (instancetype)styleWithSize:(NSInteger)size ofPart:(NSInteger)part;
@end

typedef NS_ENUM(NSInteger, SGRBarKind) {
    SGRBarKindExpanded,
    SGRBarKindContracted,
};

// What an edit moves about: a tab, a capsule, a mini-player part, or a whole island.
typedef NS_ENUM(NSInteger, SGRBarElement) {
    SGRBarElementTab,
    SGRBarElementCapsule,
    SGRBarElementPart,
    SGRBarElementIsland,
};

// Why an edit was refused. Zero is "went through", so a layout can be handed a pointer to a
// denial and left to fill it in.
typedef NS_ENUM(NSInteger, SGRBarDenial) {
    SGRBarDenialNone = 0,
    SGRBarDenialFull,       // the bar holds SGRBarMaxTabs tabs already
    SGRBarDenialEmpty,      // Expanded keeps at least one tab
    SGRBarDenialNoRoom,     // no room for that on the tab bar
    SGRBarDenialNotThere,   // the element is not in that row
    SGRBarDenialContracted, // Contracted shows only tabs Expanded has
    SGRBarDenialKind,       // that cannot go there
};

// What a tap or a gesture on an element does.
typedef NS_ENUM(NSInteger, SGRBarGesture) {
    SGRBarGestureTap,
    SGRBarGestureHold,
    SGRBarGestureDoubleTap,
    SGRBarGestureSwipeUp,
    SGRBarGestureSwipeSideways,
};

typedef NS_ENUM(NSInteger, SGRBarAction) {
    SGRBarActionTab,
    SGRBarActionPlayer,
    SGRBarActionSongInfo,
    SGRBarActionAlbum,
    SGRBarActionArtist,
    SGRBarActionSkipNext,
    SGRBarActionSkipPrevious,
    SGRBarActionCoverShader,
    SGRBarActionKeyboard,
    SGRBarActionFastForward,
    SGRBarActionRestart,
    SGRBarActionModSettings,
    SGRBarActionRecentlyPlayed,
};

@interface SGRBarLayout : NSObject <NSCopying>
@property (nonatomic, readonly) NSInteger version;
@property (nonatomic, readonly) SGRBarState *expanded;
// Whether Contracted is Expanded, kept in step, or a state of its own.
@property (nonatomic, readonly) BOOL contractedLinked;
@property (nonatomic, readonly) SGRBarState *contractedOwn;
@property (nonatomic, readonly) SGRCapsuleStyle *capsule;
@property (nonatomic, readonly) NSDictionary<NSString *, NSString *> *tabLabels;
// "tabID:gesture" or "part:gesture" -> SGRBarAction.
@property (nonatomic, readonly) NSDictionary<NSString *, NSNumber *> *gestures;

- (instancetype)initWithExpanded:(SGRBarState *)expanded
                     contracted:(SGRBarState *)contracted
                        capsule:(SGRCapsuleStyle *)capsule
                      tabLabels:(NSDictionary<NSString *, NSString *> *)tabLabels
                       gestures:(NSDictionary<NSString *, NSNumber *> *)gestures;

+ (instancetype)layoutFromJSONString:(NSString *)json;
- (NSString *)JSONString;
// A layout that fits `tabs`, dropping what is gone and appending what is new from `fallback`.
- (instancetype)validatedForTabs:(NSArray<NSString *> *)tabs fallback:(SGRBarLayout *)fallback;

- (SGRBarState *)stateFor:(SGRBarKind)kind selectedTab:(NSString *)selectedTab;
- (BOOL)editable:(SGRBarKind)kind;
- (SGRBarLayout *)with:(SGRBarElement)element kind:(SGRBarKind)kind;
- (SGRBarDenial)admit:(SGRBarElement)element to:(NSUInteger)row kind:(SGRBarKind)kind;

// Every edit returns a new layout and writes its refusal into `denial` (NULL is fine).
- (SGRBarLayout *)insertingTab:(NSString *)tabID
                      intoRow:(NSUInteger)row
                      atIndex:(NSUInteger)index
                        state:(SGRBarKind)kind
                       denial:(SGRBarDenial *)denial;
- (SGRBarLayout *)insertingTab:(NSString *)tabID
                    asIslandAt:(NSUInteger)row
                        state:(SGRBarKind)kind
                       denial:(SGRBarDenial *)denial;
- (SGRBarLayout *)movingCapsuleToRow:(NSInteger)row state:(SGRBarKind)kind denial:(SGRBarDenial *)denial;
- (SGRBarLayout *)splittingBeforeTab:(NSString *)tabID state:(SGRBarKind)kind denial:(SGRBarDenial *)denial;
- (SGRBarLayout *)mergingAfterRow:(NSUInteger)row state:(SGRBarKind)kind denial:(SGRBarDenial *)denial;
- (SGRBarLayout *)removingElement:(SGRBarElement)element state:(SGRBarKind)kind denial:(SGRBarDenial *)denial;
- (SGRBarLayout *)insertingPart:(NSString *)part atIndex:(NSInteger)index state:(SGRBarKind)kind denial:(SGRBarDenial *)denial;
- (SGRBarLayout *)settingArtist:(NSInteger)artist state:(SGRBarKind)kind;
- (SGRBarLayout *)settingProgress:(NSInteger)progress state:(SGRBarKind)kind;
- (SGRBarLayout *)settingCapsule:(SGRCapsuleStyle *)capsule;
- (SGRBarLayout *)settingLabel:(NSString *)label forTab:(NSString *)tabID;
- (SGRBarLayout *)settingAction:(SGRBarAction)action forElement:(NSString *)elementID gesture:(SGRBarGesture)gesture denial:(SGRBarDenial *)denial;
- (SGRBarLayout *)settingContractedLinked:(BOOL)linked;
// Tabs the Contracted bar drops because Expanded shows more than it has room for.
- (NSArray<NSString *> *)tabsDroppedWhenContracted;

- (SGRBarAction)actionForElement:(NSString *)elementID gesture:(SGRBarGesture)gesture;
- (BOOL)showsLabelForTab:(NSString *)tabID byDefault:(BOOL)fallback;
@end
