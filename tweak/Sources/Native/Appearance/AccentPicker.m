// The native look's accent picker: a row of swatches (Spotify's green, Apple Music's red, the colours
// picked before) over the system colour picker, with Done and Cancel. Accent.x owns the accent itself
// and its hooks; this is the UI that picks it.
#import "Core/SGCore.h"
#import "Appearance.h"
#import "Settings/SGPageStyle.h"

static NSString *sg_hexOf(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return nil;
    return [NSString stringWithFormat:@"%02lX%02lX%02lX", lround(r * 255), lround(g * 255), lround(b * 255)];
}

static UIColor *sg_colorOf(NSString *hex) {
    if (hex.length != 6) return nil;
    unsigned rgb = 0;
    if (![[NSScanner scannerWithString:hex] scanHexInt:&rgb]) return nil;
    return [UIColor colorWithRed:((rgb >> 16) & 0xFF) / 255.0 green:((rgb >> 8) & 0xFF) / 255.0 blue:(rgb & 0xFF) / 255.0 alpha:1];
}

UIColor *SGAccentSpotifyGreen(void) {
    return [UIColor colorWithRed:0x1E / 255.0 green:0xD7 / 255.0 blue:0x60 / 255.0 alpha:1];
}

UIColor *SGAccentAppleMusicRed(void) {
    return [UIColor colorWithRed:0xFA / 255.0 green:0x2D / 255.0 blue:0x48 / 255.0 alpha:1];
}

NSArray<UIColor *> *SGAccentRecentColors(void) {
    NSArray<NSString *> *stored = [NSUserDefaults.standardUserDefaults arrayForKey:SGKeyAccentRecent];
    NSMutableArray<UIColor *> *colors = [NSMutableArray array];
    for (NSString *hex in stored) {
        UIColor *color = sg_colorOf(hex);
        if (color) [colors addObject:color];
    }
    return colors;
}

void SGAccentRemember(UIColor *color) {
    NSString *hex = sg_hexOf(color);
    if (!hex.length) return;
    NSMutableArray<NSString *> *recent = [[NSUserDefaults.standardUserDefaults arrayForKey:SGKeyAccentRecent] mutableCopy] ?: [NSMutableArray array];
    [recent removeObject:hex];
    [recent insertObject:hex atIndex:0];
    while (recent.count > 6) [recent removeLastObject];
    [NSUserDefaults.standardUserDefaults setObject:recent forKey:SGKeyAccentRecent];
}

#pragma mark - swatches

@interface SGAccentSwatches ()
@property (nonatomic, copy) NSArray<UIColor *> *colors;
@property (nonatomic, strong) NSMutableArray<UIButton *> *buttons;
@property (nonatomic) NSInteger selected;
@end

@implementation SGAccentSwatches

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

@end

#pragma mark - page

@interface SGAccentPickerPage ()
@property (nonatomic, strong) UILabel *heading;
@property (nonatomic, strong) UIButton *cancelButton;
@property (nonatomic, strong) UIButton *doneButton;
@property (nonatomic, strong) SGAccentSwatches *swatches;
@property (nonatomic, strong) UIColorPickerViewController *picker;
@property (nonatomic, strong) UIColor *chosen;
@end

@implementation SGAccentPickerPage

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;

    _heading = [UILabel new];
    _heading.text = @"Accent colour";
    _heading.font = SGTitleFont();
    _heading.textColor = UIColor.whiteColor;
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

    _swatches = [SGAccentSwatches new];
    NSMutableArray<UIColor *> *colors = [NSMutableArray arrayWithObjects:SGAccentSpotifyGreen(), SGAccentAppleMusicRed(), nil];
    [colors addObjectsFromArray:SGAccentRecentColors()];
    NSString *startHex = sg_hexOf(SGAccentColor());
    NSInteger selected = -1;
    for (NSUInteger i = 0; i < colors.count; i++) {
        if ([sg_hexOf(colors[i]) isEqualToString:startHex]) selected = i;
    }
    [_swatches showColors:colors selected:selected];
    __weak typeof(self) weakSelf = self;
    _swatches.picked = ^(NSInteger index) {
        if (index >= 0 && index < (NSInteger)colors.count) weakSelf.picker.selectedColor = colors[index];
    };
    [self.view addSubview:_swatches];

    _chosen = SGAccentColor() ?: SGAccentSpotifyGreen();
    _picker = [UIColorPickerViewController new];
    _picker.supportsAlpha = NO;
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
    self.swatches.frame = CGRectMake(16, top + 44, width - 32, 36);
    self.picker.view.frame = CGRectMake(0, top + 92, width, MAX(0, self.view.bounds.size.height - top - 92));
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
