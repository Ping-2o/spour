// The canvas editor for the tab bar: the bar drawn large, its tabs and the capsule moved by
// dragging, a tray of everything that can go on it and an inspector for what is picked. Ported
// from Chroma's SGRBarEditorController/Canvas/Inspector/Model/Step/Tile/Tray/Item/Touch/Op
// (01-core-dylib-members.md).
//
// Chroma's editor also drives a shader preview and a live capsule. Here the canvas draws the plan
// from Bar.h, the capsule is a tinted placeholder and the shader is the one the Visualizer owns
// (SGRBarShader in Redesigned/Visualizer), so no shader class is defined on this side.
#import <UIKit/UIKit.h>
#import "Bar.h"
#import "BarModel.h"
#import "Settings/SGPage.h"

// A page Mod Settings' search can look through. Chroma defines it on its own pages; this is the
// part the Navbar and editor pages use.
@protocol SGSearchablePage <NSObject>
- (NSArray *)searchSections;
- (BOOL)revealRowTitled:(NSString *)title inSection:(NSString *)section;
@end

// One undo step: the whole editor state, so undo is a restore and nothing has to be reversed.
@interface SGRBarEditorStep : NSObject
@property (nonatomic, readonly) SGRBarLayout *layout;
@property (nonatomic, readonly) NSArray<NSDictionary *> *entries;
@property (nonatomic, readonly) NSInteger artists;
@end

// The editor's document: the layout being edited, the entries it is made of, and the undo history.
@interface SGRBarEditorModel : NSObject
@property (nonatomic, readonly) SGRBarLayout *layout;
@property (nonatomic, readonly) NSArray<NSDictionary *> *entries;
@property (nonatomic, readonly) NSInteger artists;
@property (nonatomic, readonly) BOOL canUndo;
@property (nonatomic, readonly) BOOL canRedo;

- (instancetype)initWithLayout:(SGRBarLayout *)layout entries:(NSArray<NSDictionary *> *)entries artists:(NSInteger)artists;
- (void)startOverWithLayout:(SGRBarLayout *)layout entries:(NSArray<NSDictionary *> *)entries artists:(NSInteger)artists;
- (SGRBarEditorStep *)step;
- (void)restore:(SGRBarEditorStep *)step;
- (void)indexEntries;
- (BOOL)commitLayout:(SGRBarLayout *)layout;
- (BOOL)commitLayout:(SGRBarLayout *)layout entries:(NSArray<NSDictionary *> *)entries artists:(NSInteger)artists;
- (void)undo;
- (void)redo;
- (NSDictionary *)entryOfTab:(NSString *)tabID;
- (NSString *)titleOfTab:(NSString *)tabID;
- (UIImage *)glyphOfTab:(NSString *)tabID lit:(BOOL)lit;
- (NSArray<NSString *> *)knownTabs;
- (BOOL)labelShownForTab:(NSString *)tabID;
- (NSString *)litTab;
- (SGRBarState *)state:(SGRBarKind)kind;
@end

// What a drag would do: move an element to one edge of another, add a part, drop something. The
// canvas makes one from a point, the controller commits it or shows its denial.
@interface SGRBarEditorOp : NSObject
@property (nonatomic, readonly) SGRBarElement kind;
@property (nonatomic, readonly) NSString *ref;
@property (nonatomic, readonly) BOOL after;
@property (nonatomic, readonly) NSInteger value;
@property (nonatomic, readonly) SGRBarDenial denial;
+ (instancetype)opWithKind:(SGRBarElement)kind ref:(NSString *)ref after:(BOOL)after value:(NSInteger)value;
- (NSString *)summary;
@end

// One element of the bar on the canvas: a tab, the capsule or a part, with its glyph and label.
@interface SGRBarEditorItem : UIView
@property (nonatomic, copy) NSString *element;
@property (nonatomic) SGRBarElement elementKind;
@property (nonatomic) NSInteger part;
@property (nonatomic, readonly) UIView *content;
@property (nonatomic, readonly) UIImageView *glyph;
@property (nonatomic, readonly) UILabel *label;
@property (nonatomic, readonly) UIView *fill;
@property (nonatomic) BOOL showsLabel;
@property (nonatomic) BOOL leaving;
@property (nonatomic) CGRect lineFrame;
@property (nonatomic) CGFloat coverRadius;
@property (nonatomic, weak) id canvas;
- (instancetype)initWithElement:(NSString *)element;
- (void)setPlaceholder:(BOOL)placeholder radius:(CGFloat)radius;
@end

// A tab or part to add, in the tray.
@interface SGRBarEditorTile : UIView
@property (nonatomic, copy) NSString *key;
@property (nonatomic, readonly) UIView *icon;
@property (nonatomic, copy) void (^activate)(void);
- (instancetype)initWithKey:(NSString *)key image:(UIImage *)image name:(NSString *)name round:(BOOL)round dimmed:(BOOL)dimmed;
@end

// The tray of everything that can go on the bar, by kind (tabs, parts), one row shown until it
// is expanded.
@interface SGRBarEditorTray : UIView
@property (nonatomic) BOOL dropTarget;
@property (nonatomic, readonly) BOOL scrolls;
@property (nonatomic, readonly) UIScrollView *scrollView;
@property (nonatomic, copy) void (^activate)(NSString *key);
@property (nonatomic) BOOL inRow;
@property (nonatomic, readonly) BOOL expanded;
@property (nonatomic, readonly) CGFloat rowHeight;
@property (nonatomic, copy) void (^expandedChanged)(BOOL expanded);
- (instancetype)initWithModel:(SGRBarEditorModel *)model;
- (void)showAll;
- (void)setExpanded:(BOOL)expanded animated:(BOOL)animated;
- (void)reloadForKind:(SGRBarKind)kind;
- (void)placeLine;
- (void)placeRows;
- (SGRBarEditorTile *)tileAt:(CGPoint)point;
- (CGRect)frameOfTile:(NSString *)key;
- (void)bumpTile:(NSString *)key;
@end

// The editor's own touch: a tap, a hold and a drag, with the velocity a drop uses.
@interface SGRBarEditorTouch : UIGestureRecognizer
@property (nonatomic, readonly) BOOL tapped;
@property (nonatomic, readonly) CGPoint start;
@property (nonatomic, readonly) CGPoint velocity;
@property (nonatomic, readonly) NSTimeInterval held;
@property (nonatomic, copy) BOOL (^mayDrag)(void);
@end

// The bar drawn for editing: islands, tabs and capsule per the plan, a ring on the selection and
// gaps where a dragged element would land.
@interface SGRBarEditorCanvas : UIView
@property (nonatomic, readonly) SGRBarEditorModel *model;
@property (nonatomic, readonly) SGRBarLayout *layout;
@property (nonatomic, readonly) SGRBarKind kind;
@property (nonatomic, readonly) SGRBarState *state;
@property (nonatomic, readonly) const SGRBarPlan *plan;
@property (nonatomic, copy) NSString *placeholder;
@property (nonatomic, copy) NSString *selected;
@property (nonatomic, copy) NSArray *(^actionsFor)(NSString *element);
@property (nonatomic, copy) void (^activate)(NSString *element);
@property (nonatomic) BOOL shaderPreview;
@property (nonatomic, copy) NSString *shaderIdentifier;
@property (nonatomic) BOOL shaderResting;
@property (nonatomic, copy) void (^shaderReady)(void);
@property (nonatomic) BOOL shaderTouchesOnly;
- (void)restShader;
- (instancetype)initWithModel:(SGRBarEditorModel *)model plain:(BOOL)plain;
- (UIView *)pill:(NSString *)text size:(CGFloat)size;
- (void)glassDidChange;
- (CGRect)barBounds;
- (CGRect)frameOfElement:(NSString *)element;
- (UIView *)viewOfElement:(NSString *)element;
- (SGRBarEditorItem *)itemFor:(NSString *)element;
- (void)configure:(SGRBarEditorItem *)item;
- (CGFloat)radiusOf:(NSString *)element frame:(CGRect)frame;
- (void)showLayout:(SGRBarLayout *)layout kind:(SGRBarKind)kind animated:(BOOL)animated;
- (void)showFade:(BOOL)show;
- (BOOL)drawnByCapsule:(NSString *)element;
- (CGFloat)contentAlphaOf:(NSString *)element;
- (BOOL)hidesItem:(NSString *)element;
- (BOOL)fits:(SGRBarState *)state kind:(SGRBarKind)kind;
- (void)applyPlaceholder;
- (void)setSelected:(NSString *)selected;
- (void)placeRing;
- (void)placeDecorations;
- (void)setGuidesShown:(BOOL)shown lit:(BOOL)lit;
- (NSString *)elementAt:(CGPoint)point;
- (NSArray<NSString *> *)rowItems;
- (NSArray<NSString *> *)rowItemsWithIslands:(NSArray<NSString *> *)islands;
- (NSArray<NSString *> *)tabsOfIsland:(NSInteger)island;
- (NSString *)refOfItem:(NSString *)item skip:(NSString *)skip;
- (SGRBarEditorOp *)opForDragging:(NSString *)element at:(CGPoint)point;
- (UIView *)ghostForElement:(NSString *)element;
@end

// The inspector: the options for what is selected, one row per action.
@interface SGRBarEditorInspector : UIView
@property (nonatomic, copy) void (^closed)(void);
@property (nonatomic, copy) void (^backTapped)(void);
- (void)showTitle:(NSString *)title back:(BOOL)back rows:(NSArray<UIView *> *)rows;
@end

// The page: the canvas over a backdrop, the Expanded/Contracted segment, undo/redo, the tray and
// the inspector, saving back to "spotifyglass.redesign.navbar.layout".
@interface SGRBarEditorController : UIViewController <SGSearchablePage>
@property (nonatomic, copy) NSArray *(^options)(NSString *element);
@property (nonatomic, copy) NSArray *(^search)(NSString *query);
@property (nonatomic, copy) NSArray *(^rows)(void);
@end
