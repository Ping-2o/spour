#import "SGRVisualizerSettings.h"
#import "SGRShaderPicker.h"
#import "SGRShaderParamControl.h"
#import "Shared/Visualizer/Visualizer.h"
#import "Shared/Visualizer/VisualizerView.h"
#import "Shared/Shader/SGShaderCatalog.h"
#import "Redesigned/Kit/SGRAccent.h"
#import "Settings/SGPageStyle.h"
#import "VisualizerKeys.h"
#import "Core/SGCore.h"

// A page of the selected shader's parameters, one control each: from the manifest when the catalog
// describes them, else guessed from the stored value's kind: a number that is only 0 or 1 is a
// switch, a number a slider, a "#RRGGBBAA" string a colour and anything else a choice of one.
@interface SGRShaderParamsPage : UIViewController
@property (nonatomic, copy) NSString *shader;
@property (nonatomic, copy) NSArray<SGShaderParam *> *params;
@property (nonatomic, copy) NSDictionary<NSString *, id> *values;
@end

@implementation SGRShaderParamsPage
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Shader settings";
    self.view.backgroundColor = UIColor.systemBackgroundColor;
    UIScrollView *scroll = [UIScrollView new];
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];
    UIStackView *stack = [[UIStackView alloc] init];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 8;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [stack.topAnchor constraintEqualToAnchor:scroll.topAnchor constant:16],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.trailingAnchor constant:-20],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.bottomAnchor constant:-24],
        [stack.widthAnchor constraintEqualToAnchor:scroll.widthAnchor constant:-40],
    ]];
    if (_params.count) {
        for (SGShaderParam *param in _params) {
            SGRShaderParamControl *control = [[SGRShaderParamControl alloc] initWithShader:_shader param:param];
            [stack addArrangedSubview:control];
        }
        return;
    }
    if (!_values.count) {
        UILabel *empty = [UILabel new];
        empty.text = @"This shader has no adjustable parameters.";
        empty.textColor = UIColor.secondaryLabelColor;
        empty.textAlignment = NSTextAlignmentCenter;
        empty.numberOfLines = 0;
        [stack addArrangedSubview:empty];
        return;
    }
    for (NSString *identifier in [_values.allKeys sortedArrayUsingSelector:@selector(localizedCaseInsensitiveCompare:)]) {
        id value = _values[identifier];
        SGShaderParam *param = [SGShaderParam new];
        param.identifier = identifier;
        param.label = identifier;
        if ([value isKindOfClass:NSNumber.class]) {
            BOOL boolean = [value isKindOfClass:NSNumber.class] && strcmp(((NSNumber *)value).objCType, "c") == 0;
            param.type = boolean ? SGShaderParamTypeToggle : SGShaderParamTypeNumber;
            param.minimum = 0;
            param.maximum = 1;
            param.step = 0.01;
        } else if ([value isKindOfClass:NSString.class] && [(NSString *)value hasPrefix:@"#"]) {
            param.type = SGShaderParamTypeColor;
        } else {
            param.type = SGShaderParamTypeChoice;
            param.options = @[[value description]];
        }
        param.defaultValue = value;
        SGRShaderParamControl *control = [[SGRShaderParamControl alloc] initWithShader:_shader param:param];
        [stack addArrangedSubview:control];
    }
}
@end

static void note(NSNotificationName name) {
    [NSNotificationCenter.defaultCenter postNotificationName:name object:nil];
}

static SGModRow *shaderRow(void) {
    SGModRow *row = SGPageRow(@"Scene shader", ^UIViewController *{
        SGRShaderPicker *picker = [[SGRShaderPicker alloc] initWithSource:@"Scenes" edit:NO];
        picker.catalogKind = @"scene";
        picker.selection = ^NSString *{ return SGRSceneShaderID(); };
        return picker;
    });
    row.value = ^NSString *{
        SGShaderEntry *entry = [SGShaderCatalog.sharedCatalog entryNamed:SGRSceneShaderID()];
        return entry.displayName ?: entry.name ?: @"Bars";
    };
    row.symbol = @"sparkles";
    return row;
}

static SGModRow *barShaderRow(void) {
    SGModRow *row = SGPageRow(@"Tab bar shader style", ^UIViewController *{
        SGRShaderPicker *picker = [[SGRShaderPicker alloc] initWithSource:@"Tab bar" edit:NO];
        picker.catalogKind = @"bar";
        picker.selection = ^NSString *{ return SGRBarShaderID(); };
        picker.chosen = ^(NSString *identifier) { SGRSetBarShaderID(identifier); };
        return picker;
    });
    row.value = ^NSString *{
        SGShaderEntry *entry = [SGShaderCatalog.sharedCatalog entryNamed:SGRBarShaderID()];
        return entry.displayName ?: entry.name ?: @"Waveform";
    };
    row.symbol = @"rectangle.3.group";
    return row;
}

static SGModRow *paramsRow(void) {
    SGModRow *row = SGPageRow(@"Shader settings", ^UIViewController *{
        SGShaderEntry *entry = [SGShaderCatalog.sharedCatalog entryNamed:SGRSceneShaderID()];
        SGRShaderParamsPage *page = [SGRShaderParamsPage new];
        page.shader = entry.name ?: @"Bars";
        page.params = entry.params;
        page.values = SGVisualizerParams();
        return page;
    });
    row.value = ^NSString *{
        SGShaderEntry *entry = [SGShaderCatalog.sharedCatalog entryNamed:SGRSceneShaderID()];
        NSUInteger count = entry.params.count ?: SGVisualizerParams().count;
        return [NSString stringWithFormat:@"%lu", (unsigned long)count];
    };
    row.symbol = @"slider.horizontal.3";
    return row;
}

static SGModRow *resetPlayedRow(void) {
    return SGActionRow(@"Start shuffle again", @"Forget what shuffle has played", ^{
        SGVisualizerSetList(SGKeyVisualizerShufflePlayed, @[]);
        note(SGVisualizerShuffleDidChangeNotification);
    });
}

static SGModRow *barSwitch(NSString *title, NSString *key) {
    SGModRow *row = SGOptionRow(title, nil, key);
    row.changed = ^(BOOL on) { note(SGRBarShaderDidChangeNotification); };
    return row;
}

static SGModRow *fluidSlider(NSString *title, NSString *field, double maximum) {
    return SGSliderRow(title, nil, 0, maximum, 0.05, ^double {
        SGRWarpLook look = SGRWarpLookNow();
        if ([field isEqualToString:@"speed"]) return look.speed;
        if ([field isEqualToString:@"warp"]) return look.warp;
        if ([field isEqualToString:@"blur"]) return look.blur;
        if ([field isEqualToString:@"saturation"]) return look.saturation;
        if ([field isEqualToString:@"brightness"]) return look.brightness;
        return look.grain;
    }, ^(double value) {
        SGRSetWarpLookValue(field, value);
    }, ^NSString *(double value) {
        return [NSString stringWithFormat:@"%.2f", value];
    });
}

static SGModSection *shaderSection(void) {
    SGModRow *apple = SGOptionRow(@"Apple style fluid", nil, SGRKeyFluidApple);
    apple.changed = ^(BOOL on) { note(SGRFluidLookDidChangeNotification); };
    return SGNotedSection(@"Shader looks", @[
        barSwitch(@"Tab bar shader", SGRKeyBarShader),
        barShaderRow(),
        barSwitch(@"Preview on the bar", SGRKeyBarShaderDemo),
        barSwitch(@"Show shader store", SGRKeyBarShaderStoreShown),
        barSwitch(@"Shaders allowed", SGRKeyBarShadersGate),
        apple,
        SGWithSymbol(fluidSlider(@"Speed", @"speed", 2), @"speedometer"),
        SGWithSymbol(fluidSlider(@"Warp", @"warp", 1), @"water.waves"),
        SGWithSymbol(fluidSlider(@"Blur", @"blur", 1), @"drop"),
        SGWithSymbol(fluidSlider(@"Saturation", @"saturation", 2), @"circle.lefthalf.filled"),
        SGWithSymbol(fluidSlider(@"Brightness", @"brightness", 2), @"sun.max"),
        SGWithSymbol(fluidSlider(@"Grain", @"grain", 1), @"circle.grid.3x3"),
    ], @"The tab bar shader draws around the bar; the fluid look is the artwork behind the player. The bar itself is another page's.");
}

static NSArray<SGModSection *> *sections(void) {
    SGModRow *shuffle = SGOptionRow(@"Shuffle", @"Change shader from the lists", SGKeyVisualizerShuffle);
    shuffle.changed = ^(BOOL on) { note(SGVisualizerShuffleDidChangeNotification); };
    SGModRow *noRepeat = SGOptionRow(@"Each once before repeating", nil, SGKeyVisualizerShuffleNoRepeat);
    noRepeat.changed = ^(BOOL on) { note(SGVisualizerShuffleDidChangeNotification); };
    SGModRow *heat = SGOptionRow(@"Ignore heat warnings", @"Keep drawing when the phone is hot", SGKeyVisualizerIgnoreHeat);
    heat.changed = ^(BOOL on) { note(SGVisualizerIgnoreHeatDidChangeNotification); };

    SGModRow *manage = SGPageRow(@"Collections", ^UIViewController *{
        return [[SGRShaderPicker alloc] initWithSource:@"Favourites" edit:YES];
    });
    manage.value = ^NSString *{ return [NSString stringWithFormat:@"%lu", (unsigned long)SGVisualizerCollectionNames().count]; };
    manage.symbol = @"square.stack";

    SGModRow *newCollection = SGActionRow(@"New collection…", nil, ^{
        SGRShaderPicker *picker = [[SGRShaderPicker alloc] initWithSource:@"All" edit:YES];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:picker];
        [SGTopController() presentViewController:nav animated:YES completion:^{ [picker newCollection]; }];
    });
    newCollection.symbol = @"plus.square.on.square";

    return @[
        SGNotedSection(@"Visualizer", @[
            SGOptionRow(@"Visualizer", @"The moving background behind the player", SGKeyVisualizer),
            shaderRow(),
            paramsRow(),
            SGOptionRow(@"Lyrics in the Visualizer", nil, SGKeyVisualizerLyrics),
            SGOptionRow(@"Pictures", @"The cover, the artist's name and photo", SGKeyVisualizerPictures),
        ], @"The shader draws behind the player when it is on. Changes apply at once."),
        SGNotedSection(@"Shuffle", @[
            shuffle, noRepeat,
            resetPlayedRow(),
        ], @"Shuffle picks from the favourites, the collections and the recent shaders."),
        SGNotedSection(@"Collections", @[manage, newCollection], nil),
        SGNotedSection(@"Heat", @[heat], @"A hot phone pauses the shader unless this is on."),
        shaderSection(),
    ];
}

@implementation SGRVisualizerSettings
- (instancetype)init {
    if (!(self = [super initWithTitle:@"Visualizer" intro:nil sections:sections() footer:nil])) return nil;
    return self;
}

// The preview above the rows: the real Visualizer in demo mode, so the shader is seen while it is
// set rather than only after leaving the page.
- (void)viewDidLoad {
    [super viewDidLoad];
    SGVisualizerView *preview = [[SGVisualizerView alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, 180)];
    preview.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    preview.demo = YES;
    [preview setDemoTitle:@"Visualizer" artist:@"Spour" album:nil duration:207];
    preview.accent = SGRAccentColor() ?: SGRAccentSpotifyGreen();
    preview.running = YES;
    preview.clipsToBounds = YES;
    preview.layer.cornerRadius = 16;
    preview.layer.cornerCurve = kCACornerCurveContinuous;
    self.tableView.tableHeaderView = preview;
}
@end

SGModRow *SGRVisualizerRow(void) {
    return SGWithSymbol(SGPageRow(@"Visualizer", ^UIViewController *{ return [SGRVisualizerSettings new]; }),
                        @"waveform.path.ecg");
}
