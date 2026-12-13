// The redesign's accent picker: a row of swatches (Spotify's green, Apple Music's red, the colours
// picked before) over the system colour picker, with Done and Cancel. The hook file SGRAccent.x owns
// the accent itself; this is the UI that picks it.
#import "Core/SGCore.h"
#import "SGRAccent.h"
#import "SGRTokens.h"
#import "Settings/SGTilePicker.h"
#import "Shared/Player/PlayerState.h"

NSNotificationName const SGRAccentChangedNotification = @"SGRAccentChangedNotification";

@interface SGRAccentWatcher : NSObject <SGPlayerStateObserver>
@property (class, nonatomic, readonly) SGRAccentWatcher *shared;
@end

static NSString *hexOf(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return nil;
    return [NSString stringWithFormat:@"%02lX%02lX%02lX", lround(r * 255), lround(g * 255), lround(b * 255)];
}

static UIColor *colorOf(NSString *hex) {
    if (hex.length != 6) return nil;
    unsigned rgb = 0;
    if (![[NSScanner scannerWithString:hex] scanHexInt:&rgb]) return nil;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1];
}

UIColor *SGRAccentSpotifyGreen(void) {
    return [UIColor colorWithRed:0x1E / 255.0 green:0xD7 / 255.0 blue:0x60 / 255.0 alpha:1];
}

UIColor *SGRAccentAppleMusicRed(void) {
    return [UIColor colorWithRed:0xFA / 255.0 green:0x2D / 255.0 blue:0x48 / 255.0 alpha:1];
}

NSArray<UIColor *> *SGRAccentRecentColors(void) {
    NSArray<NSString *> *stored = [NSUserDefaults.standardUserDefaults arrayForKey:SGRKeyAccentRecent];
    NSMutableArray<UIColor *> *colors = [NSMutableArray array];
    for (NSString *hex in stored) {
        UIColor *color = colorOf(hex);
        if (color) [colors addObject:color];
    }
    return colors;
}

void SGRAccentRemember(UIColor *color) {
    NSString *hex = hexOf(color);
    if (!hex.length) return;
    NSMutableArray<NSString *> *recent = [[NSUserDefaults.standardUserDefaults arrayForKey:SGRKeyAccentRecent] mutableCopy] ?: [NSMutableArray array];
    [recent removeObject:hex];
    [recent insertObject:hex atIndex:0];
    while (recent.count > 6) [recent removeLastObject];
    [NSUserDefaults.standardUserDefaults setObject:recent forKey:SGRKeyAccentRecent];
}

BOOL SGRAccentAutoEnabled(void) {
    return SGInt(SGRKeyAccentAuto, 0) != 0;
}

#pragma mark - swatches

@interface SGRAccentSwatches ()
@property (nonatomic, copy) NSArray<UIColor *> *colors;
@property (nonatomic, strong) NSMutableArray<UIButton *> *buttons;
@property (nonatomic) NSInteger selected;
@end

@implementation SGRAccentSwatches

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _buttons = [NSMutableArray array];
    return self;
}

- (void)showColors:(NSArray<UIColor *> *)colors selected:(NSInteger)selected {
    for (UIButton *button in self.buttons) [button removeFromSuperview];
    [self.buttons removeAllObjects];
    self.colors = colors;
    self.selected = selected;
    for (NSUInteger i = 0; i < colors.count; i++) {
        UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
        button.backgroundColor = colors[i];
        button.layer.cornerRadius = 18;
        button.layer.borderWidth = 2;
        button.layer.borderColor = (i == (NSUInteger)selected ? UIColor.whiteColor : UIColor.clearColor).CGColor;
        button.tag = i;
        button.accessibilityLabel = [NSString stringWithFormat:@"Colour %lu", (unsigned long)i + 1];
        [button addTarget:self action:@selector(tapped:) forControlEvents:UIControlEventTouchUpInside];
        [self addSubview:button];
        [self.buttons addObject:button];
    }
    [self setNeedsLayout];
}

- (void)tapped:(UIButton *)button {
    self.selected = button.tag;
    for (UIButton *other in self.buttons) {
        other.layer.borderColor = (other.tag == button.tag ? UIColor.whiteColor : UIColor.clearColor).CGColor;
    }
    if (self.picked) self.picked(button.tag);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat size = 36, gap = 12, x = 0;
    for (UIButton *button in self.buttons) {
        button.frame = CGRectMake(x, 0, size, size);
        x += size + gap;
    }
}

- (CGSize)intrinsicContentSize {
    return CGSizeMake(self.buttons.count * 48, 36);
}

@end

#pragma mark - strip

static NSInteger rgbOf(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return -1;
    return (NSInteger)((lround(MIN(1, MAX(0, r)) * 255) << 16) | (lround(MIN(1, MAX(0, g)) * 255) << 8) | lround(MIN(1, MAX(0, b)) * 255));
}

static NSString *nameOf(UIColor *color) {
    NSString *hex = hexOf(color);
    if ([hex isEqualToString:hexOf(SGRAccentSpotifyGreen())]) return @"Spotify";
    if ([hex isEqualToString:hexOf(SGRAccentAppleMusicRed())]) return @"Apple Music";
    return hex.length ? [@"#" stringByAppendingString:hex] : @"";
}

@interface SGRAccentStrip ()
@property (nonatomic, strong) SGTileStrip *strip;
@property (nonatomic, copy) NSArray<UIColor *> *colors;
@end

@implementation SGRAccentStrip

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:SGRAccentChangedNotification object:nil];
    [SGRAccentWatcher shared];
    [self refresh];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [self refresh];
}

- (void)refresh {
    NSMutableArray<UIColor *> *colors = [NSMutableArray arrayWithObjects:SGRAccentSpotifyGreen(), SGRAccentAppleMusicRed(), nil];
    for (UIColor *color in SGRAccentRecentColors()) {
        BOOL seen = NO;
        for (UIColor *other in colors) if ([hexOf(other) isEqualToString:hexOf(color)]) { seen = YES; break; }
        if (!seen) [colors addObject:color];
    }
    UIColor *current = SGRAccentColor();
    if (current) {
        BOOL seen = NO;
        for (UIColor *other in colors) if ([hexOf(other) isEqualToString:hexOf(current)]) { seen = YES; break; }
        if (!seen) [colors addObject:current];
    }
    self.colors = colors;

    NSInteger selected = -1;
    for (NSUInteger i = 0; i < colors.count; i++) {
        if ([hexOf(colors[i]) isEqualToString:hexOf(current)]) { selected = i; break; }
    }
    NSMutableArray<SGTile *> *tiles = [NSMutableArray arrayWithCapacity:colors.count];
    for (UIColor *color in colors) {
        SGTile *tile = [SGTile new];
        tile.title = nameOf(color);
        tile.color = color;
        [tiles addObject:tile];
    }
    [self.strip removeFromSuperview];
    __weak typeof(self) weakSelf = self;
    NSArray<UIColor *> *picked = colors;
    self.strip = [[SGTileStrip alloc] initWithTiles:tiles shape:SGTileShapeCircle current:selected pick:^(NSInteger index) {
        if (index < 0 || index >= (NSInteger)picked.count) return;
        UIColor *color = picked[index];
        NSInteger rgb = rgbOf(color);
        if (rgb < 0) return;
        SGSetInt(SGRKeyAccent, rgb);
        SGRAccentRemember(color);
        [NSNotificationCenter.defaultCenter postNotificationName:SGRAccentChangedNotification object:weakSelf];
    }];
    [self addSubview:self.strip];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    self.strip.frame = self.bounds;
}

@end

#pragma mark - watcher

@interface SGRAccentWatcher ()
@property (nonatomic, copy) NSString *seen;
@end

@implementation SGRAccentWatcher

+ (SGRAccentWatcher *)shared {
    static SGRAccentWatcher *watcher;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        watcher = [self new];
        SGAddPlayerStateObserver(watcher);
    });
    return watcher;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSString *uri = SGURIString(state.track.URI);
    if (!uri.length || [uri isEqualToString:self.seen]) return;
    self.seen = uri;
    [NSNotificationCenter.defaultCenter postNotificationName:SGRAccentChangedNotification object:self];
}

// The web player reports dictionaries rather than a state; a track change there arrives the same way.
- (void)playerDidReport:(NSDictionary *)report {
    NSString *uri = report[@"track"];
    if (![uri isKindOfClass:NSString.class] || [uri isEqualToString:self.seen]) return;
    self.seen = uri;
    [NSNotificationCenter.defaultCenter postNotificationName:SGRAccentChangedNotification object:self];
}

@end

#pragma mark - page

@interface SGRAccentPickerPage ()
@property (nonatomic, strong) UILabel *heading;
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, strong) UIButton *doneButton;
@property (nonatomic, strong) SGRAccentStrip *strip;
@property (nonatomic, strong) UIColorPickerViewController *picker;
@property (nonatomic, strong) UIColor *chosen;
@end

@implementation SGRAccentPickerPage

- (instancetype)init {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _withAlpha = NO;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGRNeutralField();
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    _heading = [UILabel new];
    _heading.text = self.pickTitle.length ? self.pickTitle : @"Accent colour";
    _heading.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    _heading.textColor = SGRPrimary();
    _heading.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_heading];

    _cancelButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_cancelButton setTitle:@"Cancel" forState:UIControlStateNormal];
    [_cancelButton addTarget:self action:@selector(cancel) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_cancelButton];

    _doneButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [_doneButton setTitle:@"Done" forState:UIControlStateNormal];
    _doneButton.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    [_doneButton addTarget:self action:@selector(done) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_doneButton];

    _strip = [SGRAccentStrip new];
    __weak typeof(self) weakSelf = self;
    _strip.picked = ^(UIColor *color) {
        weakSelf.picker.selectedColor = color;
    };
    [self.view addSubview:_strip];

    _chosen = self.startColor ?: SGRAccentColor() ?: SGRAccentSpotifyGreen();
    _picker = [UIColorPickerViewController new];
    _picker.supportsAlpha = self.withAlpha;
    _picker.selectedColor = _chosen;
    _picker.delegate = self;
    [self addChildViewController:_picker];
    _picker.view.backgroundColor = UIColor.clearColor;
    [self.view addSubview:_picker.view];
    [_picker didMoveToParentViewController:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width;
    CGFloat top = self.view.safeAreaInsets.top + 8;
    self.heading.frame = CGRectMake(0, top, width, 30);
    self.cancelButton.frame = CGRectMake(16, top, 70, 30);
    self.doneButton.frame = CGRectMake(width - 86, top, 70, 30);
    self.strip.frame = CGRectMake(0, top + 44, width, 86);
    self.picker.view.frame = CGRectMake(0, top + 144, width, MAX(0, self.view.bounds.size.height - top - 144));
}

- (void)colorPickerViewController:(UIColorPickerViewController *)picker didSelectColor:(UIColor *)color continuously:(BOOL)continuously {
    self.chosen = color;
}

- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)picker {
    self.chosen = picker.selectedColor;
}

- (void)done {
    if (self.completion) self.completion(self.chosen);
}

- (void)cancel {
    if (self.completion) self.completion(nil);
}

@end
