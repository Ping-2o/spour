// The canvas editor: see BarEditor.h. Ported from Chroma's SGRBarEditor* classes; the plan comes
// from Bar.h (the same arithmetic the bar uses), and the shader types are the Visualizer's own
// (Redesigned/Visualizer/BarShader.h), so nothing here redefines SGRBarShader.
#import "Core/SGCore.h"
#import "BarEditor.h"
#import "BarIslands.h"
#import "Navbar.h"
#import "TabEditor.h"
#import "Redesigned/Kit/SGRGlass.h"
#import "Redesigned/Kit/SGRTokens.h"
#import "Redesigned/Visualizer/BarShader.h"
#import "Redesigned/Visualizer/VisualizerKeys.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Navigation/Links.h"
#import <objc/message.h>

static NSString *const kTabPrefix = @"tab:";
static NSString *const kPartPrefix = @"part:";
static NSString *const kIslandPrefix = @"island:";
static NSString *const kCapsuleElement = @"capsule";

static NSString *tabElement(NSString *tabID) { return [kTabPrefix stringByAppendingString:tabID ?: @""]; }
static NSString *partElement(NSInteger part) { return [NSString stringWithFormat:@"%@%ld", kPartPrefix, (long)part]; }
static NSString *islandElement(NSInteger island) { return [NSString stringWithFormat:@"%@%ld", kIslandPrefix, (long)island]; }

static BOOL isTabElement(NSString *element) { return [element hasPrefix:kTabPrefix]; }
static BOOL isPartElement(NSString *element) { return [element hasPrefix:kPartPrefix]; }
static BOOL isIslandElement(NSString *element) { return [element hasPrefix:kIslandPrefix]; }
static NSString *tabOfElement(NSString *element) { return isTabElement(element) ? [element substringFromIndex:kTabPrefix.length] : nil; }

// The mini player's parts, in the order the tray offers them.
static NSArray<NSString *> *partNames(void) {
    return @[@"Cover", @"Song Title", @"Artist", @"Progress", @"Shuffle", @"Repeat", @"Lyrics", @"Queue", @"Devices", @"Speed", @"Save", @"More"];
}

static NSArray<NSString *> *actionNames(void) {
    return @[@"Tab", @"Player", @"Song Info", @"Album", @"Artist", @"Skip Next", @"Skip Previous",
             @"Cover & Shader", @"Keyboard", @"Fast-Forward", @"Restart", @"Mod Settings", @"Recently Played"];
}

static NSArray<NSString *> *gestureNames(void) {
    return @[@"Tap", @"Hold", @"Double Tap", @"Swipe Up", @"Swipe Sideways"];
}

// Where a tab sits in a state, as row and index, or -1 for a tab that is not on it.
static NSInteger rowOfTab(SGRBarState *state, NSString *tabID) {
    return [state islandOfTab:tabID];
}

static NSInteger indexOfTab(SGRBarState *state, NSString *tabID) {
    NSInteger island = [state islandOfTab:tabID];
    return island < 0 ? -1 : (NSInteger)[state.groups[(NSUInteger)island] indexOfObject:tabID];
}

#pragma mark - SGRBarEditorStep

@interface SGRBarEditorStep ()
@property (nonatomic, readwrite) SGRBarLayout *layout;
@property (nonatomic, readwrite) NSArray<NSDictionary *> *entries;
@property (nonatomic, readwrite) NSInteger artists;
@end

@implementation SGRBarEditorStep
@end

#pragma mark - SGRBarEditorModel

@interface SGRBarEditorModel ()
@property (nonatomic, readwrite) SGRBarLayout *layout;
@property (nonatomic, readwrite) NSArray<NSDictionary *> *entries;
@property (nonatomic, readwrite) NSInteger artists;
@end

@implementation SGRBarEditorModel {
    NSMutableArray<SGRBarEditorStep *> *_past;
    NSMutableArray<SGRBarEditorStep *> *_future;
    NSDictionary<NSString *, NSDictionary *> *_byID;
}

- (instancetype)initWithLayout:(SGRBarLayout *)layout entries:(NSArray<NSDictionary *> *)entries artists:(NSInteger)artists {
    if (!(self = [super init])) return nil;
    [self startOverWithLayout:layout entries:entries artists:artists];
    return self;
}

- (void)startOverWithLayout:(SGRBarLayout *)layout entries:(NSArray<NSDictionary *> *)entries artists:(NSInteger)artists {
    _layout = layout;
    _entries = [entries copy] ?: @[];
    _artists = artists;
    _past = [NSMutableArray array];
    _future = [NSMutableArray array];
    [self indexEntries];
}

- (SGRBarEditorStep *)step {
    SGRBarEditorStep *step = [SGRBarEditorStep new];
    step.layout = _layout;
    step.entries = _entries;
    step.artists = _artists;
    return step;
}

- (void)restore:(SGRBarEditorStep *)step {
    _layout = step.layout;
    _entries = step.entries;
    _artists = step.artists;
    [self indexEntries];
}

- (void)indexEntries {
    NSMutableDictionary *byID = [NSMutableDictionary dictionary];
    for (NSDictionary *entry in _entries) {
        NSString *ident = entry[SGRNavbarID];
        if ([ident isKindOfClass:NSString.class]) byID[ident] = entry;
    }
    _byID = byID;
}

- (BOOL)canUndo { return _past.count > 0; }
- (BOOL)canRedo { return _future.count > 0; }

- (BOOL)commitLayout:(SGRBarLayout *)layout {
    return [self commitLayout:layout entries:_entries artists:_artists];
}

- (BOOL)commitLayout:(SGRBarLayout *)layout entries:(NSArray<NSDictionary *> *)entries artists:(NSInteger)artists {
    if (!layout || [layout isEqual:_layout]) return NO;
    [_past addObject:[self step]];
    if (_past.count > 80) [_past removeObjectAtIndex:0];
    [_future removeAllObjects];
    _layout = layout;
    _entries = [entries copy] ?: @[];
    _artists = artists;
    [self indexEntries];
    return YES;
}

- (void)undo {
    if (!_past.count) return;
    [_future addObject:[self step]];
    SGRBarEditorStep *step = _past.lastObject;
    [_past removeLastObject];
    [self restore:step];
}

- (void)redo {
    if (!_future.count) return;
    [_past addObject:[self step]];
    SGRBarEditorStep *step = _future.lastObject;
    [_future removeLastObject];
    [self restore:step];
}

- (NSDictionary *)entryOfTab:(NSString *)tabID {
    return tabID ? _byID[tabID] : nil;
}

- (NSString *)titleOfTab:(NSString *)tabID {
    NSDictionary *entry = [self entryOfTab:tabID];
    NSString *title = entry[SGRNavbarTitle];
    if ([title isKindOfClass:NSString.class] && title.length) return title;
    if (!entry) for (NSString *stock in SGRNavbarStock()) if ([stock isEqualToString:tabID]) return tabID;
    return tabID ?: @"";
}

- (UIImage *)glyphOfTab:(NSString *)tabID lit:(BOOL)lit {
    NSDictionary *entry = [self entryOfTab:tabID];
    NSString *icon = entry[SGRNavbarIcon] ?: (lit ? @"player" : @"star");
    BOOL symbol = [entry[SGRNavbarSymbol] boolValue];
    CGSize size = CGSizeMake(24, 24);
    if (symbol) {
        UIImage *image = [UIImage systemImageNamed:icon withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold]];
        return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }
    Class iconClass = NSClassFromString(@"SPTEncoreIcon");
    Class viewClass = NSClassFromString(@"SPTEncoreIconView");
    SEL glyphSel = NSSelectorFromString(icon);
    if (iconClass && viewClass && [iconClass respondsToSelector:glyphSel]) {
        id glyph = ((id (*)(id, SEL))objc_msgSend)(iconClass, glyphSel);
        UIView *view = glyph ? ((id (*)(id, SEL, id))objc_msgSend)([viewClass alloc], @selector(initWithIcon:), glyph) : nil;
        if (view) {
            view.frame = (CGRect){CGPointZero, size};
            [view setValue:UIColor.whiteColor forKey:@"foregroundColor"];
            [view layoutIfNeeded];
            UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
            UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
                [view.layer renderInContext:context.CGContext];
            }];
            return [image imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
        }
    }
    return [UIImage systemImageNamed:@"star.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:20 weight:UIImageSymbolWeightSemibold]];
}

- (NSArray<NSString *> *)knownTabs {
    NSMutableArray *tabs = [NSMutableArray arrayWithArray:SGRNavbarStock()];
    for (NSDictionary *entry in _entries) {
        NSString *ident = entry[SGRNavbarID];
        if ([ident isKindOfClass:NSString.class] && ![tabs containsObject:ident]) [tabs addObject:ident];
    }
    return tabs;
}

- (BOOL)labelShownForTab:(NSString *)tabID {
    return [_layout showsLabelForTab:tabID byDefault:YES];
}

- (NSString *)litTab {
    NSArray<NSString *> *tabs = [_layout stateFor:SGRBarKindExpanded selectedTab:nil].tabs;
    return tabs.count ? tabs.firstObject : nil;
}

- (SGRBarState *)state:(SGRBarKind)kind {
    return [_layout stateFor:kind selectedTab:[self litTab]];
}

@end

#pragma mark - SGRBarEditorOp

@interface SGRBarEditorOp ()
@property (nonatomic, readwrite) SGRBarElement kind;
@property (nonatomic, copy, readwrite) NSString *ref;
@property (nonatomic, readwrite) BOOL after;
@property (nonatomic, readwrite) NSInteger value;
@property (nonatomic, readwrite) SGRBarDenial denial;
@end

@implementation SGRBarEditorOp

+ (instancetype)opWithKind:(SGRBarElement)kind ref:(NSString *)ref after:(BOOL)after value:(NSInteger)value {
    SGRBarEditorOp *op = [SGRBarEditorOp new];
    op.kind = kind;
    op.ref = ref;
    op.after = after;
    op.value = value;
    return op;
}

- (NSString *)summary {
    return [NSString stringWithFormat:@"%ld %@%@", (long)self.kind, self.ref ?: @"", self.after ? @" after" : @" before"];
}

@end

#pragma mark - SGRBarEditorItem

@implementation SGRBarEditorItem {
    UIView *_track;
    CAShapeLayer *_dash;
    BOOL _showsLabel;
    BOOL _leaving;
    NSString *_element;
    SGRBarElement _elementKind;
    NSInteger _part;
    UIView *_content;
    UIImageView *_glyph;
    UILabel *_label;
    UIView *_fill;
    CGFloat _coverRadius;
    __weak id _canvas;
    CGRect _lineFrame;
}

- (instancetype)initWithElement:(NSString *)element {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _element = [element copy];
    _elementKind = isPartElement(element) ? SGRBarElementPart : isTabElement(element) ? SGRBarElementTab : isIslandElement(element) ? SGRBarElementIsland : SGRBarElementCapsule;
    _showsLabel = YES;

    _track = [UIView new];
    _track.userInteractionEnabled = NO;
    _track.backgroundColor = UIColor.clearColor;
    _dash = [CAShapeLayer layer];
    _dash.fillColor = UIColor.clearColor.CGColor;
    _dash.strokeColor = [UIColor colorWithWhite:1 alpha:0.35].CGColor;
    _dash.lineWidth = 1;
    _dash.lineDashPattern = @[@4, @3];
    [_track.layer addSublayer:_dash];
    [self addSubview:_track];

    _content = [UIView new];
    _content.userInteractionEnabled = NO;
    [self addSubview:_content];

    _fill = [UIView new];
    _fill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    _fill.layer.cornerCurve = kCACornerCurveContinuous;
    [_content addSubview:_fill];

    _glyph = [UIImageView new];
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.tintColor = SGRPrimary();
    [_content addSubview:_glyph];

    _label = [UILabel new];
    _label.font = [UIFont systemFontOfSize:9 weight:UIFontWeightSemibold];
    _label.textColor = SGRSecondary();
    _label.textAlignment = NSTextAlignmentCenter;
    [_content addSubview:_label];

    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _track.frame = self.bounds;
    _dash.frame = _track.bounds;
    _dash.path = [UIBezierPath bezierPathWithRoundedRect:CGRectInset(_track.bounds, 1, 1) cornerRadius:MIN(_coverRadius, CGRectGetHeight(_track.bounds) / 2)].CGPath;
    _content.frame = UIEdgeInsetsInsetRect(self.bounds, UIEdgeInsetsMake(2, 2, 2, 2));
    _fill.frame = _content.bounds;
    _fill.layer.cornerRadius = MIN(_coverRadius, CGRectGetHeight(_fill.bounds) / 2);
    CGFloat icon = MIN(24, CGRectGetHeight(_content.bounds) - (_showsLabel ? 12 : 0));
    _glyph.frame = CGRectMake((CGRectGetWidth(_content.bounds) - icon) / 2, _showsLabel ? 3 : (CGRectGetHeight(_content.bounds) - icon) / 2, icon, icon);
    _label.frame = CGRectMake(0, CGRectGetMaxY(_glyph.frame), CGRectGetWidth(_content.bounds), 10);
    _label.hidden = !_showsLabel;
}

- (void)setPlaceholder:(BOOL)placeholder radius:(CGFloat)radius {
    _coverRadius = radius;
    _fill.backgroundColor = placeholder ? [UIColor colorWithWhite:1 alpha:0.05] : [UIColor colorWithWhite:1 alpha:0.12];
    _track.hidden = !placeholder;
    _glyph.hidden = placeholder;
    _label.hidden = placeholder || !_showsLabel;
    [self setNeedsLayout];
}

- (NSString *)accessibilityLabel {
    return _label.text.length ? _label.text : (_elementKind == SGRBarElementCapsule ? @"Mini player" : _element);
}

- (NSArray<UIAccessibilityCustomAction *> *)accessibilityCustomActions {
    NSArray *actions = _canvas ? ((SGRBarEditorCanvas *)_canvas).actionsFor(_element) : nil;
    NSMutableArray *custom = [NSMutableArray array];
    for (NSString *title in actions) {
        if (![title isKindOfClass:NSString.class]) continue;
        [custom addObject:[[UIAccessibilityCustomAction alloc] initWithName:title target:self selector:@selector(runAction:)]];
    }
    return custom;
}

- (BOOL)runAction:(UIAccessibilityCustomAction *)action {
    if (_canvas) {
        SGRBarEditorCanvas *canvas = _canvas;
        if (canvas.activate) canvas.activate(_element);
    }
    return YES;
}

- (BOOL)accessibilityActivate {
    if (_canvas) {
        SGRBarEditorCanvas *canvas = _canvas;
        if (canvas.activate) canvas.activate(_element);
    }
    return YES;
}

- (NSString *)element { return _element; }
- (void)setElement:(NSString *)element { _element = [element copy]; }
- (SGRBarElement)elementKind { return _elementKind; }
- (void)setElementKind:(SGRBarElement)kind { _elementKind = kind; }
- (NSInteger)part { return _part; }
- (void)setPart:(NSInteger)part { _part = part; }
- (UIView *)content { return _content; }
- (UIImageView *)glyph { return _glyph; }
- (UILabel *)label { return _label; }
- (UIView *)fill { return _fill; }
- (BOOL)showsLabel { return _showsLabel; }
- (void)setShowsLabel:(BOOL)showsLabel { _showsLabel = showsLabel; [self setNeedsLayout]; }
- (BOOL)leaving { return _leaving; }
- (void)setLeaving:(BOOL)leaving { _leaving = leaving; }
- (CGRect)lineFrame { return _lineFrame; }
- (void)setLineFrame:(CGRect)frame { _lineFrame = frame; }
- (CGFloat)coverRadius { return _coverRadius; }
- (void)setCoverRadius:(CGFloat)radius { _coverRadius = radius; }
- (id)canvas { return _canvas; }
- (void)setCanvas:(id)canvas { _canvas = canvas; }

@end

#pragma mark - SGRBarEditorTile

@implementation SGRBarEditorTile {
    UIImageView *_glyph;
    UILabel *_name;
    NSString *_key;
    UIView *_icon;
    void (^_activate)(void);
}

- (instancetype)initWithKey:(NSString *)key image:(UIImage *)image name:(NSString *)name round:(BOOL)round dimmed:(BOOL)dimmed {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _key = [key copy];

    _icon = [UIView new];
    _icon.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    _icon.layer.cornerCurve = kCACornerCurveContinuous;
    _icon.layer.cornerRadius = round ? 20 : 10;
    [self addSubview:_icon];

    _glyph = [UIImageView new];
    _glyph.image = image;
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.tintColor = SGRPrimary();
    [_icon addSubview:_glyph];

    _name = [UILabel new];
    _name.text = name;
    _name.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
    _name.textColor = SGRSecondary();
    _name.textAlignment = NSTextAlignmentCenter;
    _name.numberOfLines = 1;
    [self addSubview:_name];

    self.alpha = dimmed ? 0.4 : 1;
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = name;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _icon.frame = CGRectMake((CGRectGetWidth(self.bounds) - 40) / 2, 4, 40, 40);
    _glyph.frame = _icon.bounds;
    _name.frame = CGRectMake(0, 48, CGRectGetWidth(self.bounds), 14);
}

- (BOOL)accessibilityActivate {
    if (_activate) _activate();
    return YES;
}

- (NSString *)key { return _key; }
- (void)setKey:(NSString *)key { _key = [key copy]; }
- (UIView *)icon { return _icon; }
- (void (^)(void))activate { return _activate; }
- (void)setActivate:(void (^)(void))activate { _activate = activate; }

@end

#pragma mark - SGRBarEditorTray

@implementation SGRBarEditorTray {
    SGRBarEditorModel *_model;
    UIVisualEffectView *_material;
    UIView *_wash;
    UIScrollView *_scroll;
    NSMutableArray<UIView *> *_rows;
    NSMutableDictionary<NSString *, SGRBarEditorTile *> *_tiles;
    SGRBarKind _kind;
    UIButton *_all;
    UILabel *_lineEmpty;
    CGFloat _gridHeight;
    BOOL _dropTarget;
    BOOL _inRow;
    BOOL _expanded;
    void (^_activate)(NSString *);
    void (^_expandedChanged)(BOOL);
}

- (instancetype)initWithModel:(SGRBarEditorModel *)model {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _model = model;
    _rows = [NSMutableArray array];
    _tiles = [NSMutableDictionary dictionary];

    _material = SGGlassFor(self, "trayGlass");

    _wash = [UIView new];
    _wash.backgroundColor = UIColor.clearColor;
    _wash.userInteractionEnabled = NO;
    [self addSubview:_wash];

    _scroll = [UIScrollView new];
    _scroll.showsVerticalScrollIndicator = NO;
    _scroll.alwaysBounceVertical = YES;
    [self addSubview:_scroll];

    _all = [UIButton buttonWithType:UIButtonTypeSystem];
    [_all setTitle:@"Show Everything to Add" forState:UIControlStateNormal];
    [_all addTarget:self action:@selector(allTapped) forControlEvents:UIControlEventTouchUpInside];
    [_all sizeToFit];
    [self addSubview:_all];

    _lineEmpty = [UILabel new];
    _lineEmpty.text = @"Everything is on the tab bar.";
    _lineEmpty.font = [UIFont systemFontOfSize:11];
    _lineEmpty.textColor = SGRTertiary();
    _lineEmpty.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_lineEmpty];

    [self reloadForKind:SGRBarKindExpanded];
    return self;
}

- (UIScrollView *)scrollView { return _scroll; }
- (BOOL)scrolls { return _scroll.contentSize.height > CGRectGetHeight(_scroll.bounds); }

- (void)setInRow:(BOOL)inRow {
    _inRow = inRow;
    [self setNeedsLayout];
}

- (void)showAll {
    [self setExpanded:YES animated:YES];
}

- (void)allTapped {
    [self showAll];
}

- (void)setExpanded:(BOOL)expanded animated:(BOOL)animated {
    if (_expanded == expanded) return;
    _expanded = expanded;
    _scroll.hidden = !expanded;
    _all.hidden = expanded;
    if (_expandedChanged) _expandedChanged(expanded);
    [self setNeedsLayout];
}

- (CGFloat)rowHeight {
    return _expanded ? _gridHeight : 92;
}

- (void)setDropTarget:(BOOL)dropTarget {
    _dropTarget = dropTarget;
    _wash.backgroundColor = dropTarget ? [SGRAccent() colorWithAlphaComponent:0.18] : UIColor.clearColor;
}

- (BOOL)dropTarget { return _dropTarget; }

- (void)layoutSubviews {
    [super layoutSubviews];
    _material.frame = self.bounds;
    _wash.frame = self.bounds;
    _all.frame = CGRectMake(CGRectGetWidth(self.bounds) - CGRectGetWidth(_all.bounds) - 12, CGRectGetHeight(self.bounds) - 30, CGRectGetWidth(_all.bounds), 24);
    _scroll.frame = CGRectMake(0, 0, CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds) - (_expanded ? 4 : 30));
    _lineEmpty.frame = CGRectMake(0, CGRectGetHeight(self.bounds) - 30, CGRectGetWidth(self.bounds), 20);
    [self placeRows];
}

- (UILabel *)header:(NSString *)title extra:(NSString *)extra {
    UILabel *label = [UILabel new];
    label.text = extra.length ? [NSString stringWithFormat:@"%@ · %@", title, extra] : title;
    label.font = [UIFont systemFontOfSize:10 weight:UIFontWeightSemibold];
    label.textColor = SGRTertiary();
    return label;
}

- (UILabel *)empty:(NSString *)text {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:11];
    label.textColor = SGRTertiary();
    return label;
}

- (void)addTile:(NSString *)key image:(UIImage *)image name:(NSString *)name round:(BOOL)round dimmed:(BOOL)dimmed action:(void (^)(void))action to:(NSMutableArray *)rows {
    SGRBarEditorTile *tile = [[SGRBarEditorTile alloc] initWithKey:key image:image name:name round:round dimmed:dimmed];
    tile.activate = action;
    _tiles[key] = tile;
    [rows addObject:tile];
}

- (void)reloadForKind:(SGRBarKind)kind {
    __weak typeof(self) weakSelf = self;
    _kind = kind;
    for (UIView *row in _rows) [row removeFromSuperview];
    [_rows removeAllObjects];
    [_tiles removeAllObjects];

    SGRBarState *state = [_model state:kind];
    NSArray<NSString *> *onBar = state.tabs;
    [_rows addObject:[self header:@"Tabs" extra:nil]];
    for (NSString *tabID in [_model knownTabs]) {
        BOOL on = [onBar containsObject:tabID];
        [self addTile:tabElement(tabID) image:[_model glyphOfTab:tabID lit:NO] name:[_model titleOfTab:tabID]
                round:YES dimmed:on action:^{
            SGRBarEditorTray *tray = weakSelf;
            if (tray && tray->_activate) tray->_activate(tabElement(tabID));
        } to:_rows];
    }

    [_rows addObject:[self header:@"Mini Player" extra:nil]];
    NSArray<NSString *> *parts = state.parts;
    for (NSUInteger i = 0; i < partNames().count; i++) {
        NSString *name = partNames()[i];
        BOOL on = [parts containsObject:name];
        [self addTile:partElement((NSInteger)i) image:nil name:name round:NO dimmed:on action:^{
            SGRBarEditorTray *tray = weakSelf;
            if (tray && tray->_activate) tray->_activate(partElement((NSInteger)i));
        } to:_rows];
    }
    _lineEmpty.hidden = _rows.count > 2;
    [self setNeedsLayout];
}

- (void)placeLine {
    _lineEmpty.hidden = _rows.count > 2;
}

- (void)placeRows {
    CGFloat width = CGRectGetWidth(_scroll.bounds);
    if (width < 1) return;
    CGFloat y = 6, cell = (width - 12) / 4;
    NSInteger column = 0;
    for (UIView *row in _rows) {
        if ([row isKindOfClass:UILabel.class]) {
            if (column) { y += 76; column = 0; }
            row.frame = CGRectMake(10, y, width - 20, 20);
            y += 24;
        } else {
            row.frame = CGRectMake(6 + column * cell, y, cell, 72);
            if (++column == 4) { column = 0; y += 76; }
        }
    }
    if (column) y += 76;
    _gridHeight = y + 6;
    _scroll.contentSize = CGSizeMake(width, _gridHeight);
}

- (SGRBarEditorTile *)tileAt:(CGPoint)point {
    CGPoint inScroll = [self convertPoint:point toView:_scroll];
    for (NSString *key in _tiles) {
        SGRBarEditorTile *tile = _tiles[key];
        if (CGRectContainsPoint(tile.frame, inScroll)) return tile;
    }
    return nil;
}

- (CGRect)frameOfTile:(NSString *)key {
    SGRBarEditorTile *tile = _tiles[key];
    if (!tile) return CGRectZero;
    return [tile convertRect:tile.bounds toView:self];
}

- (void)bumpTile:(NSString *)key {
    SGRBarEditorTile *tile = _tiles[key];
    if (!tile) return;
    [UIView animateWithDuration:0.08 animations:^{
        tile.transform = CGAffineTransformMakeScale(0.86, 0.86);
    } completion:^(BOOL finished) {
        [UIView animateWithDuration:0.24 delay:0 usingSpringWithDamping:0.55 initialSpringVelocity:0 options:0 animations:^{
            tile.transform = CGAffineTransformIdentity;
        } completion:nil];
    }];
}

- (void (^)(NSString *))activate { return _activate; }
- (void)setActivate:(void (^)(NSString *))activate { _activate = activate; }
- (BOOL)inRow { return _inRow; }
- (BOOL)expanded { return _expanded; }
- (void (^)(BOOL))expandedChanged { return _expandedChanged; }
- (void)setExpandedChanged:(void (^)(BOOL))expandedChanged { _expandedChanged = expandedChanged; }

@end

#pragma mark - SGRBarEditorTouch

@implementation SGRBarEditorTouch {
    UITouch *_touch;
    CFTimeInterval _downAt;
    CFTimeInterval _lastAt;
    CGPoint _last;
    BOOL _dragging;
    BOOL _tapped;
    NSTimeInterval _held;
    BOOL (^_mayDrag)(void);
    CGPoint _start;
    CGPoint _velocity;
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    _touch = touches.anyObject;
    _downAt = _lastAt = CACurrentMediaTime();
    _start = _last = [_touch locationInView:self.view];
    _dragging = NO;
    _tapped = NO;
    _held = 0;
    _velocity = CGPointZero;
    if (self.state == UIGestureRecognizerStatePossible) self.state = UIGestureRecognizerStateBegan;
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_touch) return;
    CGPoint point = [_touch locationInView:self.view];
    CFTimeInterval now = CACurrentMediaTime();
    double dt = MAX(now - _lastAt, 1.0 / 240);
    _velocity = CGPointMake((point.x - _last.x) / dt, (point.y - _last.y) / dt);
    _last = point;
    _lastAt = now;
    if (!_dragging && hypot(point.x - _start.x, point.y - _start.y) > 6) {
        if (!_mayDrag || _mayDrag()) _dragging = YES;
    }
    if (self.state == UIGestureRecognizerStateBegan || self.state == UIGestureRecognizerStateChanged) self.state = UIGestureRecognizerStateChanged;
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    CFTimeInterval now = CACurrentMediaTime();
    _held = now - _downAt;
    _tapped = !_dragging && _held < 0.45;
    if (self.state != UIGestureRecognizerStatePossible) self.state = UIGestureRecognizerStateEnded;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.state != UIGestureRecognizerStatePossible) self.state = UIGestureRecognizerStateCancelled;
    else [super touchesCancelled:touches withEvent:event];
}

- (void)reset {
    _touch = nil;
    _dragging = NO;
    _tapped = NO;
    [super reset];
}

- (BOOL)tapped { return _tapped; }
- (CGPoint)start { return _start; }
- (CGPoint)velocity { return _velocity; }
- (NSTimeInterval)held { return _held; }
- (BOOL (^)(void))mayDrag { return _mayDrag; }
- (void)setMayDrag:(BOOL (^)(void))mayDrag { _mayDrag = mayDrag; }

@end

static BOOL isCapsuleElement(NSString *element) { return [element isEqualToString:kCapsuleElement]; }

#pragma mark - SGRBarEditorCanvas

@interface SGRBarEditorCanvas ()
@property (nonatomic, readwrite) SGRBarEditorModel *model;
@property (nonatomic, readwrite) SGRBarLayout *layout;
@property (nonatomic, readwrite) SGRBarKind kind;
@property (nonatomic, readwrite) SGRBarState *state;
@end

@implementation SGRBarEditorCanvas {
    BOOL _plain;
    SGRBarPlan _plan;
    SGRBarInput _input;
    UIView *_glassHost;
    SGRBarIslands *_islands;
    UIView *_content;
    UIView *_overlay;
    NSMutableDictionary<NSString *, SGRBarEditorItem *> *_items;
    NSMutableDictionary<NSString *, NSValue *> *_frames;
    NSArray<NSString *> *_order;
    UIView *_ring;
    UIView *_edge;
    UILabel *_shortNote;
    UILabel *_badge;
    CAShapeLayer *_guide;
    CAShapeLayer *_gaps;
    CGSize _plannedSize;
    UIView *_fade;
    UIView *_blur;
    CGFloat _fadeHeight;
    SGRBarShader *_shader;
    BOOL _shaderPreview;
    BOOL _shaderResting;
    BOOL _shaderTouchesOnly;
    NSString *_placeholder;
    NSString *_selected;
    NSArray *(^_actionsFor)(NSString *);
    void (^_activate)(NSString *);
    NSString *_shaderIdentifier;
    void (^_shaderReady)(void);
}

- (instancetype)initWithModel:(SGRBarEditorModel *)model plain:(BOOL)plain {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _model = model;
    _plain = plain;
    _items = [NSMutableDictionary dictionary];
    _frames = [NSMutableDictionary dictionary];
    _order = @[];

    _glassHost = [UIView new];
    _glassHost.userInteractionEnabled = NO;
    [self addSubview:_glassHost];
    _islands = [[SGRBarIslands alloc] initIn:_glassHost effect:nil];
    [_islands addBoxesTo:_glassHost];

    _content = [UIView new];
    _content.userInteractionEnabled = NO;
    [self addSubview:_content];

    _overlay = [UIView new];
    _overlay.userInteractionEnabled = NO;
    [self addSubview:_overlay];

    _guide = [CAShapeLayer layer];
    _guide.fillColor = UIColor.clearColor.CGColor;
    _guide.strokeColor = [UIColor colorWithWhite:1 alpha:0.10].CGColor;
    _guide.lineWidth = 1;
    [_overlay.layer addSublayer:_guide];

    _gaps = [CAShapeLayer layer];
    _gaps.fillColor = UIColor.clearColor.CGColor;
    _gaps.strokeColor = [SGRAccent() colorWithAlphaComponent:0.6].CGColor;
    _gaps.lineWidth = 1;
    _gaps.lineDashPattern = @[@3, @3];
    [_overlay.layer addSublayer:_gaps];

    _ring = [UIView new];
    _ring.backgroundColor = UIColor.clearColor;
    _ring.layer.borderColor = SGRAccent().CGColor;
    _ring.layer.borderWidth = 1.5;
    _ring.layer.cornerCurve = kCACornerCurveContinuous;
    _ring.userInteractionEnabled = NO;
    [self addSubview:_ring];

    _edge = [UIView new];
    _edge.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    [self addSubview:_edge];

    _shortNote = [UILabel new];
    _shortNote.font = [UIFont systemFontOfSize:10 weight:UIFontWeightMedium];
    _shortNote.textColor = SGRTertiary();
    _shortNote.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_shortNote];

    _badge = [UILabel new];
    _badge.font = [UIFont systemFontOfSize:9 weight:UIFontWeightSemibold];
    _badge.textColor = SGRTertiary();
    _badge.textAlignment = NSTextAlignmentRight;
    [self addSubview:_badge];

    _fade = [UIView new];
    _fade.backgroundColor = [UIColor colorWithWhite:0 alpha:0.25];
    _fade.userInteractionEnabled = NO;
    [self insertSubview:_fade atIndex:0];

    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIView *)pill:(NSString *)text size:(CGFloat)size {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = [UIFont systemFontOfSize:size weight:UIFontWeightSemibold];
    label.textColor = SGRPrimary();
    [label sizeToFit];
    label.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    label.layer.cornerRadius = 8;
    label.layer.masksToBounds = YES;
    label.textAlignment = NSTextAlignmentCenter;
    label.frame = CGRectInset(label.frame, -8, -3);
    return label;
}

- (void)glassDidChange {
    [_islands setEffect:SGGlassEffect() animated:NO];
}

- (CGRect)barBounds {
    CGFloat height = MIN(64, MAX(44, CGRectGetHeight(self.bounds) - 40));
    return CGRectMake(12, 20, MAX(0, CGRectGetWidth(self.bounds) - 24), height);
}

- (const SGRBarPlan *)plan {
    return &_plan;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bar = [self barBounds];
    _glassHost.frame = self.bounds;
    _content.frame = bar;
    _overlay.frame = bar;
    _fade.frame = CGRectMake(0, CGRectGetMaxY(bar) - 8, CGRectGetWidth(self.bounds), 28);
    _edge.frame = CGRectMake(0, CGRectGetMaxY(bar) - 1, CGRectGetWidth(self.bounds), 1);
    _shortNote.frame = CGRectMake(12, CGRectGetMaxY(bar) + 6, CGRectGetWidth(self.bounds) - 24, 16);
    _badge.frame = CGRectMake(CGRectGetWidth(self.bounds) - 140, CGRectGetMaxY(bar) + 6, 128, 16);

    memset(&_input, 0, sizeof(_input));
    _input.size = bar.size;
    _input.contracted = _kind == SGRBarKindContracted;
    _input.hasTrack = _state.parts.count > 0;
    _input.selected = [_state.tabs indexOfObject:_selected ?: @""];
    _input.labels = 0;
    for (NSUInteger i = 0; i < _state.tabs.count && i < SGRBarMaxTabs; i++) _input.labels |= 1u << i;
    SGRBarComputePlan(&_plan, _state, _input, _input.contracted);
    _plannedSize = bar.size;

    unsigned int islandTabs[SGRBarMaxIslands] = {0};
    for (NSUInteger i = 0; i < _plan.islandCount; i++) islandTabs[i] = _plan.islandTabCount[i];
    [_islands applyPlan:&_plan islandTabs:islandTabs travel:NO];
    [self collectFrames];
    [self placeRing];
    [self placeDecorations];
}

- (void)replan {
    [self setNeedsLayout];
    [self layoutIfNeeded];
}

- (void)collectFrames {
    NSMutableDictionary *frames = [NSMutableDictionary dictionary];
    NSMutableArray *order = [NSMutableArray array];
    CGPoint origin = _content.frame.origin;
    for (NSUInteger i = 0; i < _plan.tabCount; i++) {
        NSString *tabID = i < _state.tabs.count ? _state.tabs[i] : nil;
        if (!tabID) continue;
        NSString *element = tabElement(tabID);
        frames[element] = [NSValue valueWithCGRect:CGRectOffset(_plan.tabFrames[i], origin.x, origin.y)];
        [order addObject:element];
    }
    if (_plan.capsuleShown) {
        frames[kCapsuleElement] = [NSValue valueWithCGRect:CGRectOffset(_plan.capsule, origin.x, origin.y)];
        [order addObject:kCapsuleElement];
        NSUInteger parts = _state.parts.count;
        for (NSUInteger i = 0; i < parts; i++) {
            CGFloat width = CGRectGetWidth(_plan.capsule) / MAX(parts, 1);
            CGRect frame = CGRectMake(CGRectGetMinX(_plan.capsule) + origin.x + i * width, CGRectGetMinY(_plan.capsule) + origin.y, width, CGRectGetHeight(_plan.capsule));
            frames[partElement((NSInteger)i)] = [NSValue valueWithCGRect:frame];
            [order addObject:partElement((NSInteger)i)];
        }
    }
    for (NSUInteger i = 0; i < _plan.islandCount; i++) {
        frames[islandElement((NSInteger)i)] = [NSValue valueWithCGRect:CGRectOffset(_plan.islandFrames[i], origin.x, origin.y)];
    }

    for (NSString *element in _items.allKeys) {
        if (frames[element]) continue;
        [_items[element] removeFromSuperview];
        [_items removeObjectForKey:element];
    }
    _frames = frames;
    _order = order;
    for (NSString *element in order) {
        SGRBarEditorItem *item = [self itemFor:element];
        [self configure:item];
        item.frame = [frames[element] CGRectValue];
    }
    [self applyPlaceholder];
}

- (SGRBarEditorItem *)itemFor:(NSString *)element {
    SGRBarEditorItem *item = _items[element];
    if (!item) {
        item = [[SGRBarEditorItem alloc] initWithElement:element];
        item.canvas = self;
        [_content addSubview:item];
        _items[element] = item;
    }
    return item;
}

- (void)configure:(SGRBarEditorItem *)item {
    NSString *element = item.element;
    NSString *tabID = tabOfElement(element);
    if (tabID) {
        item.glyph.image = [_model glyphOfTab:tabID lit:[tabID isEqualToString:_selected]];
        item.label.text = [_model titleOfTab:tabID];
        item.showsLabel = [_model labelShownForTab:tabID];
    } else if (isPartElement(element)) {
        NSInteger part = [[element substringFromIndex:kPartPrefix.length] integerValue];
        item.part = part;
        item.glyph.image = [UIImage systemImageNamed:@"circle.grid.2x2" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:14]];
        item.label.text = part < (NSInteger)partNames().count ? partNames()[(NSUInteger)part] : @"Part";
        item.showsLabel = NO;
    } else {
        item.glyph.image = [UIImage systemImageNamed:@"play.rectangle.fill" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:16]];
        item.label.text = @"Mini Player";
        item.showsLabel = NO;
    }
    [item setPlaceholder:NO radius:[self radiusOf:element frame:item.bounds]];
}

- (CGFloat)radiusOf:(NSString *)element frame:(CGRect)frame {
    return isTabElement(element) ? 10 : CGRectGetHeight(frame) / 2;
}

- (void)showLayout:(SGRBarLayout *)layout kind:(SGRBarKind)kind animated:(BOOL)animated {
    _layout = layout;
    _kind = kind;
    _state = [layout stateFor:kind selectedTab:[_model litTab]];
    void (^change)(void) = ^{ [self setNeedsLayout]; [self layoutIfNeeded]; };
    if (animated) [UIView animateWithDuration:0.25 animations:change]; else change();
}

- (void)showFade:(BOOL)show {
    _fade.hidden = !show;
}

- (BOOL)drawnByCapsule:(NSString *)element {
    return isPartElement(element);
}

- (CGFloat)contentAlphaOf:(NSString *)element {
    return 1;
}

- (BOOL)hidesItem:(NSString *)element {
    return NO;
}

- (BOOL)fits:(SGRBarState *)state kind:(SGRBarKind)kind {
    return state.tabs.count <= SGRBarMaxTabs && state.groups.count <= SGRBarMaxIslands;
}

- (void)applyPlaceholder {
    _shortNote.text = _placeholder;
    _shortNote.hidden = !_placeholder.length;
}

- (void)setPlaceholder:(NSString *)placeholder {
    _placeholder = [placeholder copy];
    [self applyPlaceholder];
}

- (void)setSelected:(NSString *)selected {
    _selected = [selected copy];
    [self placeRing];
    for (SGRBarEditorItem *item in _items.allValues) [self configure:item];
}

- (void)placeRing {
    if (!_selected || !_frames[_selected]) {
        _ring.hidden = YES;
        return;
    }
    _ring.hidden = NO;
    _ring.frame = CGRectInset([_frames[_selected] CGRectValue], -3, -3);
    _ring.layer.cornerRadius = MIN(14, CGRectGetHeight(_ring.bounds) / 2);
}

- (void)placeDecorations {
    UIBezierPath *guide = [UIBezierPath bezierPath];
    for (NSUInteger i = 0; i < _plan.islandCount; i++) {
        CGRect frame = [_frames[islandElement((NSInteger)i)] CGRectValue];
        if (CGRectIsEmpty(frame)) continue;
        [guide appendPath:[UIBezierPath bezierPathWithRoundedRect:frame cornerRadius:MIN(12, CGRectGetHeight(frame) / 2)]];
    }
    _guide.path = guide.CGPath;

    UIBezierPath *gaps = [UIBezierPath bezierPath];
    for (NSString *element in _order) {
        if (!isTabElement(element)) continue;
        [gaps appendPath:[UIBezierPath bezierPathWithRect:CGRectInset([_frames[element] CGRectValue], 4, 6)]];
    }
    _gaps.path = gaps.CGPath;
}

- (void)setGuidesShown:(BOOL)shown lit:(BOOL)lit {
    _guide.hidden = !shown;
    _gaps.hidden = !shown;
    _gaps.strokeColor = (lit ? SGRAccent() : UIColor.whiteColor).CGColor;
}

- (NSString *)elementAt:(CGPoint)point {
    for (NSString *element in _order.reverseObjectEnumerator) {
        if (CGRectContainsPoint([_frames[element] CGRectValue], point)) return element;
    }
    return nil;
}

- (NSArray<NSString *> *)rowItems {
    NSMutableArray *tabs = [NSMutableArray array];
    for (NSString *element in _order) if (isTabElement(element)) [tabs addObject:element];
    return tabs;
}

- (NSArray<NSString *> *)rowItemsWithIslands:(NSArray<NSString *> *)islands {
    NSMutableArray *items = [NSMutableArray array];
    for (NSUInteger i = 0; i < _state.groups.count; i++) {
        [items addObject:islandElement((NSInteger)i)];
        for (NSString *tabID in _state.groups[i]) [items addObject:tabElement(tabID)];
    }
    if (_plan.capsuleShown) [items addObject:kCapsuleElement];
    return items;
}

- (NSArray<NSString *> *)tabsOfIsland:(NSInteger)island {
    if (island < 0 || island >= (NSInteger)_state.groups.count) return @[];
    NSMutableArray *tabs = [NSMutableArray array];
    for (NSString *tabID in _state.groups[(NSUInteger)island]) [tabs addObject:tabElement(tabID)];
    return tabs;
}

- (NSString *)refOfItem:(NSString *)item skip:(NSString *)skip {
    NSArray *items = [self rowItems];
    NSInteger index = [items indexOfObject:item];
    if (index == NSNotFound) return nil;
    NSInteger step = [item isEqualToString:skip] ? 2 : 1;
    NSInteger next = index + step;
    if (next < 0 || next >= (NSInteger)items.count) next = index - step;
    return next >= 0 && next < (NSInteger)items.count ? items[(NSUInteger)next] : nil;
}

- (SGRBarEditorOp *)opForDragging:(NSString *)element at:(CGPoint)point {
    NSString *over = [self elementAt:point];
    if (isTabElement(element) && isTabElement(over)) {
        CGRect frame = [_frames[over] CGRectValue];
        BOOL after = point.x > CGRectGetMidX(frame);
        return [SGRBarEditorOp opWithKind:SGRBarElementTab ref:tabOfElement(over) after:after value:0];
    }
    if ([element isEqualToString:kCapsuleElement] || isCapsuleElement(over)) {
        NSInteger island = 0;
        for (NSUInteger i = 0; i < _plan.islandCount; i++) {
            if (CGRectGetMidX([_frames[islandElement((NSInteger)i)] CGRectValue]) <= point.x) island = (NSInteger)i + 1;
        }
        return [SGRBarEditorOp opWithKind:SGRBarElementCapsule ref:nil after:NO value:island];
    }
    if (isPartElement(element)) {
        return [SGRBarEditorOp opWithKind:SGRBarElementPart ref:element after:NO value:0];
    }
    return nil;
}

- (UIView *)ghostForElement:(NSString *)element {
    SGRBarEditorItem *item = _items[element];
    return item ? [item snapshotViewAfterScreenUpdates:NO] : nil;
}

- (CGRect)frameOfElement:(NSString *)element {
    return [_frames[element] CGRectValue];
}

- (UIView *)viewOfElement:(NSString *)element {
    return _items[element];
}

- (NSArray *)actionsFor:(NSString *)element { return _actionsFor ? _actionsFor(element) : @[]; }
- (void)setActionsFor:(NSArray *(^)(NSString *))actionsFor { _actionsFor = actionsFor; }
- (void)setActivate:(void (^)(NSString *))activate { _activate = activate; }
- (BOOL)shaderPreview { return _shaderPreview; }
- (void)setShaderPreview:(BOOL)preview { _shaderPreview = preview; }
- (BOOL)shaderResting { return _shaderResting; }
- (void)setShaderResting:(BOOL)resting { _shaderResting = resting; }
- (BOOL)shaderTouchesOnly { return _shaderTouchesOnly; }
- (void)setShaderTouchesOnly:(BOOL)touchesOnly { _shaderTouchesOnly = touchesOnly; }
- (NSString *)shaderIdentifier { return _shaderIdentifier; }
- (void)setShaderIdentifier:(NSString *)identifier { _shaderIdentifier = [identifier copy]; }
- (void (^)(void))shaderReady { return _shaderReady; }
- (void)setShaderReady:(void (^)(void))ready { _shaderReady = ready; }

- (void)restShader {
    _shaderResting = YES;
    [_shader setResting:YES];
}

- (SGRBarShader *)shaderToDraw {
    return _shaderPreview ? _shader : nil;
}

// The shader is the Visualizer's own class; the canvas is only its source.
- (void)syncShader {
    if (!SGRBarShaderAllowed()) {
        [_shader setShows:NO];
        return;
    }
    if (!_shader) {
        _shader = [SGRBarShader shaderWithSource:(id<SGRBarShaderSource>)self identifier:_shaderIdentifier ?: @"bar"];
        __weak typeof(self) weakSelf = self;
        _shader.becameReady = ^{ if (weakSelf.shaderReady) weakSelf.shaderReady(); };
    }
    [_shader setShows:YES];
    [_shader placeInHost:self barTop:CGRectGetMinY([self barBounds])];
}

- (void)placeShader {
    [_shader placeInHost:self barTop:CGRectGetMinY([self barBounds])];
}

- (void)barShaderFill:(SGRBarPiece *)pieces count:(NSInteger)count moment:(SGRBarMoment *)moment in:(id)context {
    NSInteger n = 0;
    for (NSUInteger i = 0; i < _plan.islandCount && n < count; i++) {
        pieces[n++] = (SGRBarPiece){[_frames[islandElement((NSInteger)i)] CGRectValue], MIN(20, CGRectGetHeight(_plan.islandFrames[i]) / 2), 1, 1};
    }
    for (NSUInteger i = 0; i < _plan.tabCount && n < count; i++) {
        if (!isTabElement(_order.count > i ? _order[i] : @"")) continue;
        pieces[n++] = (SGRBarPiece){_plan.tabFrames[i], 10, 1, 1};
    }
    if (moment) {
        moment->contracted = _input.contracted;
        moment->tabCount = _plan.tabCount;
        moment->islandCount = _plan.islandCount;
        moment->hasTrack = _input.hasTrack;
        moment->litTab = _input.selected;
    }
}

@end

#pragma mark - SGRBarEditorInspector

@implementation SGRBarEditorInspector {
    UIScrollView *_scroll;
    UIStackView *_stack;
    UILabel *_title;
    UIButton *_close;
    UIButton *_back;
    NSString *_shownTitle;
    void (^_closed)(void);
    void (^_backTapped)(void);
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:0.08 alpha:0.98];
    self.layer.cornerRadius = 18;
    self.layer.cornerCurve = kCACornerCurveContinuous;

    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    _title.textColor = SGRPrimary();
    [self addSubview:_title];

    _close = [UIButton buttonWithType:UIButtonTypeSystem];
    [_close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    [_close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_close];

    _back = [UIButton buttonWithType:UIButtonTypeSystem];
    [_back setImage:[UIImage systemImageNamed:@"chevron.left"] forState:UIControlStateNormal];
    [_back addTarget:self action:@selector(backTappedAction) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_back];

    _scroll = [UIScrollView new];
    [self addSubview:_scroll];

    _stack = [UIStackView new];
    _stack.axis = UILayoutConstraintAxisVertical;
    _stack.spacing = 6;
    [_scroll addSubview:_stack];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _back.frame = CGRectMake(10, 10, 30, 30);
    _title.frame = CGRectMake(44, 10, CGRectGetWidth(self.bounds) - 90, 30);
    _close.frame = CGRectMake(CGRectGetWidth(self.bounds) - 40, 10, 30, 30);
    _scroll.frame = CGRectMake(0, 48, CGRectGetWidth(self.bounds), CGRectGetHeight(self.bounds) - 48);
    _stack.frame = CGRectMake(16, 0, CGRectGetWidth(_scroll.bounds) - 32, 0);
    [_stack sizeToFit];
    _scroll.contentSize = _stack.bounds.size;
}

- (void)showTitle:(NSString *)title back:(BOOL)back rows:(NSArray<UIView *> *)rows {
    _shownTitle = [title copy];
    _title.text = title;
    _back.hidden = !back;
    for (UIView *view in _stack.arrangedSubviews) {
        [_stack removeArrangedSubview:view];
        [view removeFromSuperview];
    }
    for (UIView *row in rows) [_stack addArrangedSubview:row];
    [_stack sizeToFit];
    [self setNeedsLayout];
}

- (void)closeTapped { if (_closed) _closed(); }
- (void)backTappedAction { if (_backTapped) _backTapped(); }
- (void (^)(void))closed { return _closed; }
- (void)setClosed:(void (^)(void))closed { _closed = closed; }
- (void (^)(void))backTapped { return _backTapped; }
- (void)setBackTapped:(void (^)(void))backTapped { _backTapped = backTapped; }

@end

#pragma mark - SGRBarEditorController

@interface SGRBarEditorController () <UIGestureRecognizerDelegate, UITextFieldDelegate>
@end

@implementation SGRBarEditorController {
    SGRBarEditorModel *_model;
    SGRBarKind _kind;
    NSString *_selected;
    BOOL _hint;
    UIView *_backdrop;
    SGRBarEditorCanvas *_canvas;
    SGRBarEditorCanvas *_thumb;
    UIView *_thumbBox;
    UIBarButtonItem *_undo;
    UIBarButtonItem *_redo;
    NSArray<NSDictionary *> *_writtenEntries;
    NSArray<NSDictionary *> *_storedEntries;
    BOOL _storing;
    UISegmentedControl *_segment;
    UIVisualEffectView *_linkPill;
    UILabel *_linkLabel;
    UILabel *_drops;
    UILabel *_hintLabel;
    UILabel *_note;
    UISwitch *_linkSwitch;
    SGRBarEditorTray *_tray;
    SGRBarEditorInspector *_inspector;
    BOOL _inspectorShown;
    CGFloat _keyboardLift;
    SGRBarEditorTouch *_touch;
    UISelectionFeedbackGenerator *_tick;
    UIImpactFeedbackGenerator *_thud;
    unsigned long long _noteGeneration;
    NSString *_pendingElement;
    NSString *_pendingTile;
    NSString *_dragElement;
    BOOL _dragFromBar;
    BOOL _dragFull;
    BOOL _dragBarItem;
    SGRBarEditorOp *_dragOp;
    SGRBarLayout *_dragTarget;
    NSString *_dragSig;
    CGPoint _dragAnchor;
    CGPoint _grab;
    CGPoint _denyGhost;
    CGPoint _denyFinger;
    CGPoint _origin;
    BOOL _denied;
    BOOL _snapped;
    BOOL _centered;
    SGRBarDenial _denial;
    UIView *_ghost;
    UIViewPropertyAnimator *_landing;
    NSArray *(^_options)(NSString *);
    NSArray *(^_search)(NSString *);
    NSArray *(^_rows)(void);
}

- (instancetype)init {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _kind = SGRBarKindExpanded;
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (UIStatusBarStyle)preferredStatusBarStyle { return UIStatusBarStyleLightContent; }

- (BOOL)spt_prefersTabBarHidden { return YES; }

- (UIBarButtonItem *)item:(NSString *)symbol action:(SEL)action {
    return [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:symbol] style:UIBarButtonItemStylePlain target:self action:action];
}

- (void)enable:(UIBarButtonItem *)item symbol:(NSString *)symbol on:(BOOL)on {
    item.enabled = on;
}

- (void)makeBarItems {
    _undo = [self item:@"arrow.uturn.backward" action:@selector(undoTapped)];
    _redo = [self item:@"arrow.uturn.forward" action:@selector(redoTapped)];
    self.navigationItem.leftBarButtonItems = @[_undo, _redo];
    self.navigationItem.rightBarButtonItems = @[[[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone target:self action:@selector(leave)]];
}

- (UILabel *)label:(CGFloat)size weight:(UIFontWeight)weight alpha:(CGFloat)alpha {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = [UIColor colorWithWhite:1 alpha:alpha];
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    __weak typeof(self) weakSelf = self;
    self.view.backgroundColor = UIColor.blackColor;
    [self makeBarItems];
    [self startModel];

    _backdrop = [UIView new];
    _backdrop.backgroundColor = [UIColor colorWithWhite:0.03 alpha:1];
    [self.view addSubview:_backdrop];

    _canvas = [[SGRBarEditorCanvas alloc] initWithModel:_model plain:NO];
    _canvas.activate = ^(NSString *element) { [weakSelf select:element]; };
    _canvas.actionsFor = ^NSArray *(NSString *element) { return [weakSelf optionsFor:element]; };
    [self.view addSubview:_canvas];

    _thumbBox = [UIView new];
    _thumbBox.backgroundColor = [UIColor colorWithWhite:1 alpha:0.04];
    _thumbBox.layer.cornerRadius = 8;
    _thumbBox.userInteractionEnabled = YES;
    [_thumbBox addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(thumbTapped)]];
    [self.view addSubview:_thumbBox];
    _thumb = [[SGRBarEditorCanvas alloc] initWithModel:_model plain:YES];
    [_thumbBox addSubview:_thumb];

    _segment = [[UISegmentedControl alloc] initWithItems:@[@"Expanded", @"Contracted"]];
    _segment.selectedSegmentIndex = 0;
    [_segment addTarget:self action:@selector(segmentChanged:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:_segment];

    _linkPill = SGGlassFor(self.view, "linkPill");
    _linkPill.userInteractionEnabled = NO;
    _linkSwitch = [UISwitch new];
    _linkSwitch.onTintColor = SGGreen();
    [_linkSwitch addTarget:self action:@selector(linkChanged:) forControlEvents:UIControlEventValueChanged];
    [_linkPill.contentView addSubview:_linkSwitch];
    _linkLabel = [self label:10 weight:UIFontWeightSemibold alpha:0.6];
    _linkLabel.text = @"Contracted follows Expanded";
    [_linkPill.contentView addSubview:_linkLabel];

    _drops = [self label:10 weight:UIFontWeightMedium alpha:0.45];
    [self.view addSubview:_drops];
    _hintLabel = [self label:11 weight:UIFontWeightMedium alpha:0.55];
    _hintLabel.text = @"Drag to move, tap to edit.";
    _hintLabel.numberOfLines = 2;
    [self.view addSubview:_hintLabel];
    _note = [self label:11 weight:UIFontWeightSemibold alpha:0.85];
    _note.alpha = 0;
    [self.view addSubview:_note];

    _tray = [[SGRBarEditorTray alloc] initWithModel:_model];
    _tray.activate = ^(NSString *key) { [weakSelf addFromTray:key]; };
    [self.view addSubview:_tray];

    _inspector = [[SGRBarEditorInspector alloc] initWithFrame:CGRectZero];
    _inspector.hidden = YES;
    _inspector.closed = ^{ [weakSelf hideInspector]; };
    _inspector.backTapped = ^{ [weakSelf hideInspector]; };
    [self.view addSubview:_inspector];

    _touch = [SGRBarEditorTouch new];
    _touch.delegate = self;
    _touch.mayDrag = ^BOOL {
        typeof(self) strongSelf = weakSelf;
        return strongSelf && (strongSelf->_dragOp != nil || strongSelf->_dragElement != nil);
    };
    [_touch addTarget:self action:@selector(touched:)];
    [_canvas addGestureRecognizer:_touch];
    [_tray addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(trayTapped:)]];

    _tick = [UISelectionFeedbackGenerator new];
    _thud = [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboardChanged:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [self refresh:NO];
}

- (void)startModel {
    _storedEntries = SGRNavbarLayout();
    _writtenEntries = _storedEntries;
    SGRBarLayout *layout = SGRNavbarBarLayout();
    _model = [[SGRBarEditorModel alloc] initWithLayout:layout entries:SGRNavbarEntries() artists:0];
    _selected = _model.litTab;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    self.navigationController.navigationBarHidden = NO;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self store];
}

- (CGFloat)headerTop {
    return CGRectGetMinY(self.navigationController.navigationBar.frame) + 44;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = CGRectGetWidth(self.view.bounds);
    CGFloat top = [self headerTop];
    _backdrop.frame = self.view.bounds;
    _segment.frame = CGRectMake(16, top + 4, width - 32, 30);
    _linkPill.frame = CGRectMake(16, CGRectGetMaxY(_segment.frame) + 8, width - 32, 36);
    _linkSwitch.frame = CGRectMake(CGRectGetWidth(_linkPill.bounds) - 60, 6, 51, 31);
    _linkLabel.frame = CGRectMake(12, 0, CGRectGetWidth(_linkPill.bounds) - 78, 36);
    _hintLabel.frame = CGRectMake(16, CGRectGetMaxY(_linkPill.frame) + 6, width - 32, 30);
    _drops.frame = CGRectMake(16, CGRectGetMaxY(self.view.bounds) - 30, width - 32, 16);

    CGRect tray = [self trayFrame];
    _tray.frame = tray;
    _canvas.frame = CGRectMake(0, CGRectGetMaxY(_hintLabel.frame) + 4, width, MAX(0, CGRectGetMinY(tray) - CGRectGetMaxY(_hintLabel.frame) - 12));
    _thumbBox.frame = CGRectMake(16, CGRectGetMaxY(_canvas.frame) - 100, width - 32, 78);
    _thumb.frame = _thumbBox.bounds;
    _note.frame = CGRectMake(16, top + 6, width - 32, 20);
    if (_inspectorShown) _inspector.frame = [self panelFrame];
}

- (CGRect)panelFrame {
    CGFloat top = [self headerTop] + 6;
    return CGRectMake(8, top, CGRectGetWidth(self.view.bounds) - 16, CGRectGetHeight(self.view.bounds) - top - 8);
}

- (CGRect)trayFrame {
    CGFloat height = _tray.rowHeight;
    return CGRectMake(8, CGRectGetHeight(self.view.bounds) - height - 22, CGRectGetWidth(self.view.bounds) - 16, height);
}

- (void)refresh:(BOOL)animated {
    [self refreshBar:animated];
    [self refreshHeader];
    [self refreshInspector];
}

- (void)refreshBar:(BOOL)animated {
    [_canvas showLayout:_model.layout kind:_kind animated:animated];
    [_canvas setSelected:_selected];
    [_thumb showLayout:_model.layout kind:_kind animated:NO];
    [_thumb setSelected:_selected];
    [_tray reloadForKind:_kind];
}

- (CGRect)frameIn:(UIView *)view of:(UIView *)other {
    return [other convertRect:other.bounds toView:view];
}

- (void)refreshThumb {
    [_thumb showLayout:_model.layout kind:_kind animated:NO];
}

- (void)refreshHeader {
    _segment.enabled = YES;
    _linkSwitch.on = _model.layout.contractedLinked;
    _linkSwitch.enabled = _kind == SGRBarKindContracted || YES;
    _undo.enabled = _model.canUndo;
    _redo.enabled = _model.canRedo;
    _drops.text = [NSString stringWithFormat:@"%lu tabs · %lu islands", (unsigned long)_model.layout.expanded.tabs.count, (unsigned long)_model.layout.expanded.groups.count];
    _linkLabel.text = _model.layout.contractedLinked ? @"Contracted follows Expanded" : @"Contracted has its own";
}

- (NSString *)dropsNote {
    return _drops.text;
}

- (void)note:(NSString *)text {
    unsigned long long generation = ++_noteGeneration;
    _note.text = text;
    [UIView animateWithDuration:0.15 animations:^{ _note.alpha = 1; } completion:^(BOOL finished) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (generation != self->_noteGeneration) return;
            [UIView animateWithDuration:0.3 animations:^{ self->_note.alpha = 0; }];
        });
    }];
}

- (BOOL)commit:(SGRBarLayout *)layout {
    return [self commit:layout entries:_model.entries artists:_model.artists];
}

- (BOOL)commit:(SGRBarLayout *)layout entries:(NSArray<NSDictionary *> *)entries artists:(NSInteger)artists {
    BOOL changed = [_model commitLayout:layout entries:entries artists:artists];
    if (changed) {
        _selected = _model.litTab;
        [self refresh:YES];
    }
    return changed;
}

- (void)store {
    if (_storing) return;
    _storing = YES;
    NSMutableArray *ordered = [NSMutableArray array];
    NSMutableSet *onBar = [NSMutableSet setWithArray:_model.layout.expanded.tabs];
    for (NSString *tabID in _model.layout.expanded.tabs) {
        for (NSDictionary *entry in _model.entries) if ([entry[SGRNavbarID] isEqual:tabID]) { [ordered addObject:entry]; break; }
    }
    // A tab of Spotify's that was taken off stays in the list, hidden; a tab of the mod's goes.
    for (NSDictionary *entry in _model.entries) {
        if ([onBar containsObject:entry[SGRNavbarID]]) continue;
        if (![entry[SGRNavbarURI] isKindOfClass:NSString.class]) continue;
        NSMutableDictionary *hidden = [entry mutableCopy];
        hidden[SGRNavbarHidden] = @YES;
        [ordered addObject:hidden];
    }
    _writtenEntries = ordered;
    SGRSetNavbarLayout(ordered);
    SGRRefreshTabBar();
    _storing = NO;
}

- (void)layoutStored {
    _storedEntries = SGRNavbarLayout();
    [_model startOverWithLayout:SGRNavbarBarLayout() entries:SGRNavbarEntries() artists:0];
    [self refresh:NO];
}

- (void)shrinksChanged {
    [self refresh:YES];
}

- (void)reloadFromStore {
    [self layoutStored];
}

- (BOOL)commitOrNote:(SGRBarLayout *)layout denial:(SGRBarDenial)denial {
    if (denial != SGRBarDenialNone) {
        [self note:[self denialText:denial]];
        [_thud impactOccurred];
        return NO;
    }
    return [self commit:layout];
}

- (NSString *)denialText:(SGRBarDenial)denial {
    switch (denial) {
        case SGRBarDenialFull: return [NSString stringWithFormat:@"The tab bar holds %lu tabs at most", (unsigned long)SGRBarMaxTabs];
        case SGRBarDenialEmpty: return @"Expanded keeps at least one tab";
        case SGRBarDenialContracted: return @"Contracted shows only tabs Expanded has";
        case SGRBarDenialNoRoom: return @"No room for that on the tab bar";
        default: return @"That can't go there";
    }
}

- (void)showKind:(SGRBarKind)kind {
    _kind = kind;
    [self refresh:YES];
}

- (void)segmentChanged:(UISegmentedControl *)segment {
    [self showKind:(SGRBarKind)segment.selectedSegmentIndex];
}

- (void)thumbTapped {
    [self showKind:_kind == SGRBarKindExpanded ? SGRBarKindContracted : SGRBarKindExpanded];
    _segment.selectedSegmentIndex = _kind;
}

- (void)linkChanged:(UISwitch *)toggle {
    [self commit:[_model.layout settingContractedLinked:toggle.on]];
}

- (void)undoTapped {
    [_model undo];
    _selected = _model.litTab;
    [self refresh:YES];
}

- (void)redoTapped {
    [_model redo];
    _selected = _model.litTab;
    [self refresh:YES];
}

- (void)resetTapped {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Use Spotify's tabs" message:@"Spotify's tabs come back in Spotify's order with their own icons and names, and the tabs you added go." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [self->_model startOverWithLayout:SGRNavbarBarLayout() entries:SGRNavbarEntries() artists:0];
        [self store];
        [self refresh:YES];
    }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (NSArray *)presentOptions {
    return _options ? _options(_selected) : nil;
}

- (void)optionsTapped {
    [self showInspector];
}

- (void)leave {
    [self store];
    [self.navigationController popViewControllerAnimated:YES];
}

- (NSArray *)searchSections {
    return @[@[@"Expanded", @"Contracted", @"Undo", @"Redo", @"Reset", @"Tabs", @"Mini Player"]];
}

- (BOOL)revealRowTitled:(NSString *)title inSection:(NSString *)section {
    return NO;
}

- (void)addFromTray:(NSString *)key {
    [_tray bumpTile:key];
    [_tick selectionChanged];
    SGRBarState *state = [_model state:_kind];
    SGRBarLayout *layout = _model.layout;
    SGRBarDenial denial = SGRBarDenialNone;
    NSString *tabID = tabOfElement(key);
    if (tabID) {
        if ([state.tabs containsObject:tabID]) {
            _selected = tabElement(tabID);
            [self select:_selected];
            return;
        }
        NSUInteger row = state.groups.count ? state.groups.count - 1 : 0;
        NSUInteger index = state.groups.count ? [state.groups.lastObject count] : 0;
        layout = [layout insertingTab:tabID intoRow:row atIndex:index state:_kind denial:&denial];
    } else if (isPartElement(key)) {
        NSInteger part = [[key substringFromIndex:kPartPrefix.length] integerValue];
        NSString *name = part < (NSInteger)partNames().count ? partNames()[(NSUInteger)part] : @"Part";
        layout = [layout insertingPart:name atIndex:-1 state:_kind denial:&denial];
        _selected = key;
    }
    [self commitOrNote:layout denial:denial];
}

- (void)presentTabSheet:(NSString *)tabID {
    NSDictionary *entry = [_model entryOfTab:tabID];
    if (!entry) return;
    SGRTabEditor *editor = [[SGRTabEditor alloc] initWithEntry:entry];
    __weak typeof(self) weakSelf = self;
    editor.changed = ^(NSDictionary *changed) {
        [weakSelf takeSheetChangesFrom:entry to:changed];
    };
    [self.navigationController pushViewController:editor animated:YES];
}

- (void)takeSheetChangesFrom:(NSDictionary *)from to:(NSDictionary *)to {
    NSMutableArray *entries = [_model.entries mutableCopy];
    NSUInteger index = [entries indexOfObject:from];
    if (index == NSNotFound) return;
    if ([to[SGRNavbarRemoved] boolValue]) {
        [entries removeObjectAtIndex:index];
    } else {
        NSMutableDictionary *mutable = [to mutableCopy];
        [mutable removeObjectForKey:SGRNavbarRemoved];
        entries[index] = mutable;
    }
    [_model commitLayout:_model.layout entries:entries artists:_model.artists];
    [self refresh:YES];
}

- (void)select:(NSString *)element {
    _selected = element;
    [_canvas setSelected:element];
    [_thumb setSelected:element];
    [self refreshInspector];
}

- (void)showInspector {
    _inspectorShown = YES;
    _inspector.hidden = NO;
    _inspector.frame = [self panelFrame];
    [self refreshInspector];
}

- (void)hideInspector {
    _inspectorShown = NO;
    _inspector.hidden = YES;
}

- (NSArray *)gestureRows:(NSString *)element {
    NSMutableArray *rows = [NSMutableArray array];
    for (NSInteger gesture = 0; gesture < 5; gesture++) {
        SGRBarAction action = [_model.layout actionForElement:element ?: @"" gesture:(SGRBarGesture)gesture];
        NSString *title = [NSString stringWithFormat:@"%@: %@", gestureNames()[(NSUInteger)gesture], actionNames()[(NSUInteger)action]];
        UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
        [button setTitle:title forState:UIControlStateNormal];
        button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
        button.tag = gesture * 100 + action;
        [button addTarget:self action:@selector(gestureTapped:) forControlEvents:UIControlEventTouchUpInside];
        button.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
        [rows addObject:button];
    }
    return rows;
}

- (void)gestureTapped:(UIButton *)button {
    NSInteger gesture = button.tag / 100;
    SGRBarAction action = (SGRBarAction)((button.tag % 100 + 1) % actionNames().count);
    [self setAction:action element:_selected gesture:(SGRBarGesture)gesture];
}

- (void)setAction:(SGRBarAction)action element:(NSString *)element gesture:(SGRBarGesture)gesture {
    SGRBarDenial denial = SGRBarDenialNone;
    SGRBarLayout *layout = [_model.layout settingAction:action forElement:element ?: @"" gesture:gesture denial:&denial];
    if ([self commitOrNote:layout denial:denial]) [self refreshInspector];
}

- (NSArray *)optionsFor:(NSString *)element {
    NSMutableArray *rows = [NSMutableArray array];
    if (isTabElement(element)) {
        NSString *tabID = tabOfElement(element);
        [rows addObject:[self rowButton:[_model labelShownForTab:tabID] ? @"Hide Label" : @"Show Label" action:@selector(labelRowTapped)]];
        [rows addObject:[self rowButton:@"Move Left" action:@selector(moveLeftTapped)]];
        [rows addObject:[self rowButton:@"Move Right" action:@selector(moveRightTapped)]];
        [rows addObject:[self rowButton:@"Split Into Island" action:@selector(splitTapped)]];
        [rows addObject:[self rowButton:@"Merge With Next Island" action:@selector(mergeTapped)]];
        [rows addObject:[self rowButton:@"Rename and Icon" action:@selector(renameTapped)]];
        [rows addObject:[self rowButton:@"Remove from Tab Bar" action:@selector(removeSelected)]];
    } else if (isPartElement(element)) {
        [rows addObject:[self rowButton:@"Move Left" action:@selector(moveLeftTapped)]];
        [rows addObject:[self rowButton:@"Move Right" action:@selector(moveRightTapped)]];
        [rows addObject:[self rowButton:@"Remove from Mini Player" action:@selector(removeSelected)]];
    } else {
        [rows addObject:[self rowButton:@"Merge Islands" action:@selector(mergeTapped)]];
        [rows addObject:[self rowButton:@"Move to Own Island" action:@selector(moveCapsuleTapped)]];
        [rows addObject:[self rowButton:@"Move Into the Tab Row" action:@selector(moveCapsuleIntoRowTapped)]];
    }
    [rows addObjectsFromArray:[self gestureRows:element]];
    return rows;
}

- (UIButton *)rowButton:(NSString *)title action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setTitle:title forState:UIControlStateNormal];
    button.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    button.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    button.frame = CGRectMake(0, 0, 10, 34);
    return button;
}

- (void)refreshInspector {
    if (!_inspectorShown) return;
    NSArray *rows = _options ? _options(_selected) : nil;
    if (!rows) rows = [self optionsFor:_selected];
    [_inspector showTitle:_selected.length ? _selected : @"Tab Bar" back:NO rows:rows];
}

- (SGRBarLayout *)modelLayout {
    return _model.layout;
}

- (void)setArtists:(NSInteger)artists {
    [_model commitLayout:_model.layout entries:_model.entries artists:artists];
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    [field resignFirstResponder];
    return YES;
}

- (void)textFieldDidEndEditing:(UITextField *)field {
    [field resignFirstResponder];
}

- (void)removeSelected {
    SGRBarState *state = [_model state:_kind];
    SGRBarDenial denial = SGRBarDenialNone;
    SGRBarLayout *layout = _model.layout;
    if (isTabElement(_selected)) {
        NSString *tabID = tabOfElement(_selected);
        NSInteger island = [state islandOfTab:tabID];
        if (island >= 0) {
            NSArray *group = state.groups[(NSUInteger)island];
            if (group.count <= 1 && state.groups.count <= 1) {
                [self commitOrNote:layout denial:SGRBarDenialEmpty];
                return;
            }
            NSMutableArray *groups = [state.groups mutableCopy];
            NSMutableArray *row = [groups[(NSUInteger)island] mutableCopy];
            [row removeObject:tabID];
            if (row.count) groups[(NSUInteger)island] = row; else [groups removeObjectAtIndex:(NSUInteger)island];
            SGRBarState *next = [[SGRBarState alloc] initWithGroups:groups capsuleSlot:MIN(state.capsuleSlot, (NSInteger)groups.count) parts:state.parts artist:state.artist progress:state.progress];
            layout = [[SGRBarLayout alloc] initWithExpanded:_kind == SGRBarKindExpanded ? next : _model.layout.expanded
                                                contracted:_kind == SGRBarKindContracted ? next : _model.layout.contractedOwn
                                                   capsule:_model.layout.capsule tabLabels:_model.layout.tabLabels gestures:_model.layout.gestures];
            _selected = nil;
        }
        [self note:[NSString stringWithFormat:@"“%@” leaves the tab bar.", [_model titleOfTab:tabID]]];
    } else if (isPartElement(_selected)) {
        layout = [layout removingElement:SGRBarElementPart state:_kind denial:&denial];
        _selected = nil;
    } else {
        layout = [layout movingCapsuleToRow:-1 state:_kind denial:&denial];
    }
    [self commitOrNote:layout denial:denial];
}

- (void)labelRowTapped {
    if (!isTabElement(_selected)) return;
    NSString *tabID = tabOfElement(_selected);
    BOOL shown = [_model labelShownForTab:tabID];
    [self commit:[_model.layout settingLabel:shown ? @"" : [_model titleOfTab:tabID] forTab:tabID]];
}

- (void)moveLeftTapped { [self moveBy:-1]; }
- (void)moveRightTapped { [self moveBy:1]; }

- (void)moveBy:(NSInteger)step {
    if (!isTabElement(_selected)) return;
    NSString *tabID = tabOfElement(_selected);
    SGRBarState *state = [_model state:_kind];
    NSInteger row = [state islandOfTab:tabID];
    if (row < 0) return;
    NSInteger index = (NSInteger)[state.groups[(NSUInteger)row] indexOfObject:tabID];
    NSInteger target = index + step;
    if (target < 0 || target >= (NSInteger)[state.groups[(NSUInteger)row] count]) return;
    SGRBarDenial denial = SGRBarDenialNone;
    SGRBarLayout *layout = [_model.layout insertingTab:tabID intoRow:(NSUInteger)row atIndex:(NSUInteger)target state:_kind denial:&denial];
    [self commitOrNote:layout denial:denial];
}

- (void)splitTapped {
    if (!isTabElement(_selected)) return;
    SGRBarDenial denial = SGRBarDenialNone;
    [self commitOrNote:[_model.layout splittingBeforeTab:tabOfElement(_selected) state:_kind denial:&denial] denial:denial];
}

- (void)mergeTapped {
    SGRBarDenial denial = SGRBarDenialNone;
    [self commitOrNote:[_model.layout mergingAfterRow:0 state:_kind denial:&denial] denial:denial];
}

- (void)renameTapped {
    if (isTabElement(_selected)) [self presentTabSheet:tabOfElement(_selected)];
}

- (void)moveCapsuleTapped {
    SGRBarDenial denial = SGRBarDenialNone;
    [self commitOrNote:[_model.layout movingCapsuleToRow:(NSInteger)[_model state:_kind].groups.count state:_kind denial:&denial] denial:denial];
}

- (void)moveCapsuleIntoRowTapped {
    SGRBarDenial denial = SGRBarDenialNone;
    [self commitOrNote:[_model.layout movingCapsuleToRow:0 state:_kind denial:&denial] denial:denial];
}

- (void)keyboardChanged:(NSNotification *)note {
    CGRect end = [note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    CGFloat height = MAX(0, CGRectGetHeight(self.view.bounds) - CGRectGetMinY(end));
    _keyboardLift = height;
    [self.view setNeedsLayout];
}

- (NSArray *)accessibilityActionsFor:(NSString *)element {
    return [self optionsFor:element];
}

- (NSArray *(^)(NSString *))options { return _options; }
- (void)setOptions:(NSArray *(^)(NSString *))options { _options = options; }
- (NSArray *(^)(NSString *))search { return _search; }
- (void)setSearch:(NSArray *(^)(NSString *))search { _search = search; }
- (NSArray *(^)(void))rows { return _rows; }
- (void)setRows:(NSArray *(^)(void))rows { _rows = rows; }

#pragma mark gestures

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    return YES;
}

- (void)trayTapped:(UITapGestureRecognizer *)tap {
    SGRBarEditorTile *tile = [_tray tileAt:[tap locationInView:_tray]];
    if (!tile) return;
    if (tile.activate) tile.activate(); else [_tray bumpTile:tile.key];
}

// A press picks the element under it; a drag previews the move the canvas works out; letting go
// commits it.
- (void)touched:(SGRBarEditorTouch *)touch {
    CGPoint point = [touch locationInView:_canvas];
    if (touch.state == UIGestureRecognizerStateBegan) {
        _dragElement = [_canvas elementAt:point];
        _grab = point;
        _origin = point;
        _dragFromBar = _dragElement != nil;
        _dragOp = nil;
        if (_dragElement) {
            [self select:_dragElement];
            _ghost = [_canvas ghostForElement:_dragElement];
            _ghost.alpha = 0.5;
            _ghost.userInteractionEnabled = NO;
            [_canvas addSubview:_ghost];
            [_canvas setGuidesShown:YES lit:NO];
        }
    } else if (touch.state == UIGestureRecognizerStateChanged) {
        if (!_dragElement) return;
        _dragOp = [_canvas opForDragging:_dragElement at:point];
        _canvas.placeholder = _dragOp ? [_dragOp summary] : @"";
        _ghost.center = CGPointMake(_ghost.center.x + point.x - _grab.x, _ghost.center.y + point.y - _grab.y);
        _grab = point;
        [_canvas setGuidesShown:YES lit:_dragOp != nil];
    } else if (touch.state == UIGestureRecognizerStateEnded || touch.state == UIGestureRecognizerStateCancelled) {
        if (_dragOp && touch.state == UIGestureRecognizerStateEnded) [self commitOp:_dragOp];
        [_ghost removeFromSuperview];
        _ghost = nil;
        _dragOp = nil;
        _dragElement = nil;
        _canvas.placeholder = @"";
        [_canvas setGuidesShown:NO lit:NO];
    }
}

- (BOOL)commitOp:(SGRBarEditorOp *)op {
    if (!op) return NO;
    SGRBarState *state = [_model state:_kind];
    SGRBarLayout *layout = _model.layout;
    SGRBarDenial denial = SGRBarDenialNone;
    switch (op.kind) {
        case SGRBarElementTab: {
            NSInteger row = rowOfTab(state, op.ref);
            NSInteger index = indexOfTab(state, op.ref) + (op.after ? 1 : 0);
            if (row < 0) return NO;
            layout = [layout insertingTab:tabOfElement(_dragElement) intoRow:(NSUInteger)row atIndex:(NSUInteger)MAX(0, index) state:_kind denial:&denial];
            break;
        }
        case SGRBarElementCapsule:
            layout = [layout movingCapsuleToRow:op.value state:_kind denial:&denial];
            break;
        case SGRBarElementPart: {
            NSInteger part = [[_dragElement substringFromIndex:kPartPrefix.length] integerValue];
            NSString *name = part < (NSInteger)partNames().count ? partNames()[(NSUInteger)part] : @"Part";
            layout = [layout insertingPart:name atIndex:0 state:_kind denial:&denial];
            break;
        }
        default:
            return NO;
    }
    return [self commitOrNote:layout denial:denial];
}

@end
