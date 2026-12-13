// The redesign's own tab bar: the glass row the tabs sit on, the lens under the selected one and
// the taps and holds it takes. Ported from Chroma's SGRCustomBar, SGRBarTabView,
// SGRBarTouchWatcher, SGRBarTouchTracker and SGRBarTabContent (01-core-dylib-members.md).
//
// This is the core of the bar. What Chroma hangs off it elsewhere is not here yet: islands and
// their morphing, the capsule mini player, shaders, the swipe between pages and the scroll
// following. The structs and methods that only serve those are left out rather than stubbed, and
// `capsule` answers nil, so the row takes the whole width.
#import <UIKit/UIKit.h>
#import "BarModel.h"

@protocol SGRBarTabActivating <NSObject>
// A tap on a tab: the bar under it decides what it does.
- (void)activateTabID:(NSString *)tabID;
@end

@class SGRCustomBar;

@protocol SGRCustomBarDelegate <NSObject>
// `again` is a second tap on the tab that was already selected.
- (void)customBar:(SGRCustomBar *)bar didPickTab:(NSString *)tabID again:(BOOL)again;
// The view a gesture action should be shown from, usually the bar itself.
- (id)customBarActionSource:(SGRCustomBar *)bar;
@end

// One tab's content: what the bar draws and what a tap does.
@interface SGRBarTabContent : NSObject
@property (nonatomic, copy) NSString *tabID;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, strong) UIImage *image;
@property (nonatomic, strong) UIImage *selectedImage;
@property (nonatomic) SGRBarAction tapAction;
@end

// One tab on the bar: a glyph over a label, with a lit (selected), previewing (dragged over) and
// held state.
@interface SGRBarTabView : UIView
@property (nonatomic, copy) NSString *tabID;
@property (nonatomic, weak) id<SGRBarTabActivating> bar;
@property (nonatomic, readonly) UIImageView *glyph;
@property (nonatomic, readonly) UILabel *label;
@property (nonatomic) BOOL showsLabel;
@property (nonatomic) BOOL lit;
@property (nonatomic) BOOL previewing;
@property (nonatomic) BOOL held;
@property (nonatomic, readonly) SGRBarTabView *twin;
@property (nonatomic) NSInteger piece;
@property (nonatomic) CGRect home;
@property (nonatomic) CGFloat homeHeight;
- (instancetype)initAsTwin;
- (void)makeTwinIn:(UIView *)host;
- (void)placeAt:(CGRect)frame twin:(CGRect)twinFrame;
- (void)setImage:(UIImage *)image selected:(UIImage *)selectedImage title:(NSString *)title;
- (void)setLit:(BOOL)lit;
- (void)setPreviewing:(BOOL)previewing;
- (void)setHeld:(BOOL)held;
- (void)showLit;
- (void)setShowsLabel:(BOOL)showsLabel;
@end

// Watches touches without ever claiming them, for a bar that only needs to know a finger is down.
@interface SGRBarTouchWatcher : UIGestureRecognizer
@end

// Follows one touch and reports where it is: the bar's contact with the tab row.
@interface SGRBarTouchTracker : UIGestureRecognizer
@end

// What one state of the bar lays out to: islands, tabs, separators, capsule and the lens.
typedef struct {
    unsigned char islandCount;
    unsigned char tabCount;
    CGRect islandFrames[SGRBarMaxIslands];
    CGFloat islandRadius[SGRBarMaxIslands];
    unsigned char islandFirstTab[SGRBarMaxIslands];
    unsigned char islandTabCount[SGRBarMaxIslands];
    CGRect tabFrames[SGRBarMaxTabs];
    signed char tabIsland[SGRBarMaxTabs];
    BOOL tabLabel[SGRBarMaxTabs];
    unsigned char separatorCount;
    CGRect separatorFrames[SGRBarMaxTabs];
    unsigned char separatorAfterRow[SGRBarMaxTabs];
    BOOL capsuleShown;
    BOOL capsuleInRow;
    CGRect capsule;
    CGFloat capsuleRadius;
    CGRect selection;
    CGFloat rowTop;
    CGFloat covered;
    BOOL fits;
} SGRBarPlan;

// The bar's own input for one layout pass.
typedef struct {
    CGSize size;
    CGFloat safeBottom;
    CGFloat safeLeading;
    CGFloat safeTrailing;
    BOOL compactHeight;
    BOOL contracted;
    BOOL hasTrack;
    BOOL edit;
    NSInteger selected;
    unsigned int labels;
    CGFloat labelWidths[SGRBarMaxTabs];
} SGRBarInput;

// Lays a state out into the plan the bar draws; the canvas editor uses the same arithmetic.
void SGRBarComputePlan(SGRBarPlan *plan, SGRBarState *state, SGRBarInput input, BOOL contracted);

@interface SGRCustomBar : UIView <SGRBarTabActivating, UIGestureRecognizerDelegate>
@property (nonatomic, weak) id<SGRCustomBarDelegate> delegate;
@property (nonatomic, readonly) SGRBarLayout *layout;
@property (nonatomic, readonly) NSString *selectedTabID;
@property (nonatomic, readonly) BOOL hasTrack;
// The mini player capsule. Not ported yet: nil.
@property (nonatomic, readonly) UIView *capsule;
@property (nonatomic, readonly, getter=isContracted) BOOL contracted;
// How far the bar reaches over the page under it, glass and fade together.
@property (nonatomic, readonly) CGFloat coveredHeight;

- (void)layoutDidChange:(SGRBarLayout *)layout;
- (void)shrinksDidChange;
- (void)glassDidChange;
- (void)setLayout:(SGRBarLayout *)layout animated:(BOOL)animated;
- (void)resolveLayout;
- (void)rederive;
- (void)measureLabels;
- (void)syncTabViews;
- (void)setTabs:(NSArray<SGRBarTabContent *> *)tabs;
- (void)setSelectedTabID:(NSString *)tabID animated:(BOOL)animated;
- (NSInteger)shownIndexOf:(NSString *)tabID;
- (void)setHasTrack:(BOOL)hasTrack animated:(BOOL)animated;
- (SGRBarInput)inputContracted:(BOOL)contracted;
- (BOOL)replanIfNeeded;
// The plan being drawn: Expanded unless the bar is contracted.
- (const SGRBarPlan *)plan;
- (NSArray<NSString *> *)shownTabs;

- (unsigned int)bitOf:(NSString *)tabID;
- (void)leaveGhostOf:(SGRBarTabView *)tab accent:(BOOL)accent lens:(CGRect)lens;
- (void)applyPlan;
- (void)apply:(unsigned long long)changed travel:(BOOL)travel;
- (void)applyIslands:(const SGRBarPlan *)plan travel:(BOOL)travel;
- (void)applyCapsule:(const SGRBarPlan *)plan parts:(unsigned long long)parts;
- (void)finishMorph;
- (void)morphAnimated:(BOOL)animated;
- (void)morphAnimated:(BOOL)animated kind:(SGRBarKind)kind;
- (void)setContracted:(BOOL)contracted animated:(BOOL)animated;
- (void)applyHidden;
- (void)setHiddenByPage:(BOOL)hidden coordinator:(id)coordinator;
- (void)keyboardWillChange:(NSNotification *)note;
- (CGFloat)topEdgeIn:(UIView *)view;
- (BOOL)showsCapsule;
- (CGRect)capsuleFrameIn:(UIView *)view radius:(CGFloat *)radius shown:(BOOL *)shown;
- (UIVisualEffect *)capsuleEffect;
- (UIVisualEffect *)capsuleGlassEffect;

- (BOOL)beginHandOff;
- (void)letPressGo;
- (void)endHandOff:(BOOL)done;
- (void)letHeldGo;
- (void)landAt:(CGFloat)y;
- (void)capsuleSetTint:(UIColor *)tint animated:(BOOL)animated;
- (void)capsuleSetPressed:(BOOL)pressed;
- (void)capsuleSetDragging:(BOOL)dragging;

- (NSInteger)tabAt:(CGPoint)point;
- (NSInteger)tabNear:(CGFloat)x islandOf:(NSInteger)island;
- (NSString *)tabIDAt:(NSInteger)index;
- (void)tracked:(SGRBarTouchTracker *)tracker;
- (void)holdFired;
- (id)actionSource;
- (void)perform:(SGRBarAction)action phase:(UIGestureRecognizerState)phase;
- (void)perform:(SGRBarAction)action phase:(UIGestureRecognizerState)phase tab:(NSString *)tabID;
- (void)tapped:(NSInteger)index scrubbed:(BOOL)scrubbed;
- (BOOL)tabActs:(NSString *)tabID;
- (void)pick:(NSString *)tabID;
- (void)activateTabID:(NSString *)tabID;

- (UIView *)lensView;
- (BOOL)lensBusy;
- (void)dropLens;
- (void)previewTabs;
- (CGFloat)swellOf:(NSInteger)index;
- (void)swell:(NSInteger)index;
- (CGRect)liftedFrameAt:(NSInteger)index;
- (void)lensDownAt:(NSInteger)index;
- (void)lensFollow:(CGPoint)point from:(NSInteger)index;
- (void)lensUpTo:(NSInteger)index;
- (void)syncAccessibility;

// The bar's shader: three layers around the glass, the islands and the tabs (SGRBarShader in
// Redesigned/Visualizer, never redefined here). syncShader makes it when a shader is on,
// placeShader stacks its layers in the bar, updateShader feeds it the moment.
- (void)syncShader;
- (void)placeShader;
- (void)updateShader;
@end
