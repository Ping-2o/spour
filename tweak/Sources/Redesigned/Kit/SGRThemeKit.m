#import "Core/SGCore.h"
#import "SGRThemeKit.h"
#import "SGRTokens.h"

NSNotificationName const SGRThemeChangedNotification = @"spotifyglass.redesign.theme.changed";

#pragma mark - helpers

static UIColor *SGRThColor(id value) {
    if ([value isKindOfClass:UIColor.class]) return value;
    if ([value isKindOfClass:NSNumber.class]) return [UIColor colorWithWhite:[value doubleValue] alpha:1];
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *hex = [value stringByReplacingOccurrencesOfString:@"#" withString:@""];
    if (hex.length < 6) return nil;
    unsigned int number = 0;
    NSScanner *scanner = [NSScanner scannerWithString:[hex substringToIndex:6]];
    if (![scanner scanHexInt:&number]) return nil;
    return [UIColor colorWithRed:((number >> 16) & 0xff) / 255.0 green:((number >> 8) & 0xff) / 255.0
                            blue:(number & 0xff) / 255.0 alpha:1];
}

static BOOL SGRThLight(UIColor *color) {
    CGFloat r = 0, g = 0, b = 0, a = 1;
    if (![color getRed:&r green:&g blue:&b alpha:&a]) return NO;
    return 0.2126 * r + 0.7152 * g + 0.0722 * b > 0.55;
}

static NSArray<SGRTheme *> *SGRThemeLibrary(void) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:SGRKeyThemesLibrary];
    NSMutableArray<SGRTheme *> *themes = [NSMutableArray array];
    if ([stored isKindOfClass:NSArray.class]) {
        for (id entry in stored) {
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            NSData *data = [NSJSONSerialization dataWithJSONObject:entry options:0 error:NULL];
            SGRTheme *theme = data ? [SGRTheme themeFromJSONData:data error:NULL] : nil;
            if (theme) [themes addObject:theme];
        }
    }
    if (!themes.count) {
        // Chroma boots on its named `chroma.black` preset; an empty "My theme" stays next to it.
        [themes addObject:[SGRTheme blackTheme]];
        [themes addObject:[SGRTheme new]];
    }
    return themes;
}

static void SGRThemeSetLibrary(NSArray<SGRTheme *> *themes) {
    NSMutableArray *json = [NSMutableArray array];
    for (SGRTheme *theme in themes) [json addObject:[theme JSONObject]];
    [NSUserDefaults.standardUserDefaults setObject:json forKey:SGRKeyThemesLibrary];
}

static void SGRThemeSave(SGRTheme *theme) {
    if (!theme) return;
    NSData *data = [theme JSONData];
    if (data) [NSUserDefaults.standardUserDefaults setObject:data forKey:SGRKeyTheme];
}

// What a stored page background can answer; Chroma's SGRPageBackground has both.
@protocol SGRPageBackgroundReading <NSObject>
- (NSDictionary *)JSONObject;
- (UIColor *)colorForPage:(NSInteger)page;
@end

#pragma mark - SGRTheme

@implementation SGRTheme

- (instancetype)init {
    if ((self = [super init])) {
        _themeID = NSUUID.UUID.UUIDString;
        _name = @"My theme";
        _appearance = 0;
        _accentSource = 0;
        _seeds = @{};
        _overrides = @{};
        _pagePerPage = @{};
    }
    return self;
}

// Chroma's default preset. Only the black page and the #2F5BFF accent are provable from the
// reference (the preset names and accented blue); the neutral ink and field are the readable
// companions of black, not values read from it.
+ (instancetype)blackTheme {
    SGRTheme *theme = [self new];
    theme.themeID = @"chroma.black";
    theme.name = @"Black";
    theme.appearance = 0;
    theme.seeds = @{
        @"background": @"#000000",
        @"field": @"#0A0A0A",
        @"accent": @"#2F5BFF",
        @"ink": @"#FFFFFF",
    };
    return theme;
}

- (id)copyWithZone:(NSZone *)zone {
    SGRTheme *copy = [[SGRTheme allocWithZone:zone] init];
    copy.themeID = self.themeID;
    copy.name = self.name;
    copy.appearance = self.appearance;
    copy.basedOn = self.basedOn;
    copy.accentSource = self.accentSource;
    copy.ambient = self.ambient;
    copy.seeds = [self.seeds copy];
    copy.overrides = [self.overrides copy];
    copy.pageBackground = [self.pageBackground respondsToSelector:@selector(copy)] ? [self.pageBackground copy] : self.pageBackground;
    copy.pagePerPage = [self.pagePerPage copy];
    return copy;
}

- (NSDictionary *)JSONObject {
    NSMutableDictionary *json = [NSMutableDictionary dictionary];
    void (^put)(NSString *, id) = ^(NSString *key, id value) { if (value) json[key] = value; };
    put(@"themeID", self.themeID);
    put(@"name", self.name);
    json[@"appearance"] = @(self.appearance);
    put(@"basedOn", self.basedOn);
    json[@"accentSource"] = @(self.accentSource);
    put(@"ambient", self.ambient);
    put(@"seeds", self.seeds);
    put(@"overrides", self.overrides);
    put(@"pagePerPage", self.pagePerPage);
    if ([self.pageBackground respondsToSelector:@selector(JSONObject)]) {
        put(@"pageBackground", [(id<SGRPageBackgroundReading>)self.pageBackground JSONObject]);
    } else if ([NSJSONSerialization isValidJSONObject:@{@"v": self.pageBackground ?: @""}]) {
        put(@"pageBackground", self.pageBackground);
    }
    return json;
}

- (NSData *)JSONData {
    NSDictionary *json = [self JSONObject];
    if (![NSJSONSerialization isValidJSONObject:json]) return nil;
    return [NSJSONSerialization dataWithJSONObject:json options:NSJSONWritingPrettyPrinted error:NULL];
}

+ (instancetype)themeFromJSONData:(NSData *)data error:(NSError **)error {
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:error] : nil;
    if (![json isKindOfClass:NSDictionary.class]) {
        if (error && !*error) *error = [NSError errorWithDomain:@"SGRTheme" code:1 userInfo:@{NSLocalizedDescriptionKey: @"The theme is not a JSON object."}];
        return nil;
    }
    SGRTheme *theme = [SGRTheme new];
    theme.themeID = json[@"themeID"];
    theme.name = json[@"name"];
    theme.appearance = [json[@"appearance"] integerValue];
    theme.basedOn = json[@"basedOn"];
    theme.accentSource = [json[@"accentSource"] integerValue];
    theme.ambient = json[@"ambient"];
    theme.seeds = [json[@"seeds"] isKindOfClass:NSDictionary.class] ? json[@"seeds"] : @{};
    theme.overrides = [json[@"overrides"] isKindOfClass:NSDictionary.class] ? json[@"overrides"] : @{};
    theme.pagePerPage = [json[@"pagePerPage"] isKindOfClass:NSDictionary.class] ? json[@"pagePerPage"] : @{};
    theme.pageBackground = json[@"pageBackground"];
    if (!theme.themeID) theme.themeID = NSUUID.UUID.UUIDString;
    if (!theme.name) theme.name = @"Theme";
    return theme;
}

- (UIColor *)colorForPage:(NSInteger)page {
    NSArray *sources = @[
        self.pagePerPage ?: @{},
        self.overrides ?: @{},
        self.seeds ?: @{},
    ];
    for (NSDictionary *source in sources) {
        for (id key in @[@(page).stringValue, @(page), @"page", @"field", @"background", @"accent", @"ink"]) {
            UIColor *color = SGRThColor(source[key]);
            if (color) return color;
        }
    }
    if ([self.pageBackground respondsToSelector:@selector(colorForPage:)]) {
        UIColor *color = [(id<SGRPageBackgroundReading>)self.pageBackground colorForPage:page];
        if (color) return color;
    }
    UIColor *background = SGRThColor(self.pageBackground);
    if (background) return background;
    return self.appearance == 1 ? [UIColor whiteColor] : SGRNeutralField();
}

@end

#pragma mark - SGRThemeSession

@implementation SGRThemeSession

+ (instancetype)sessionWithTheme:(SGRTheme *)theme {
    SGRThemeSession *session = [SGRThemeSession new];
    session.theme = theme ?: [self currentTheme];
    return session;
}

+ (SGRTheme *)currentTheme {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:SGRKeyTheme];
    SGRTheme *theme = nil;
    if ([stored isKindOfClass:NSData.class]) theme = [SGRTheme themeFromJSONData:stored error:NULL];
    else if ([stored isKindOfClass:NSDictionary.class]) {
        NSData *data = [NSJSONSerialization dataWithJSONObject:stored options:0 error:NULL];
        theme = [SGRTheme themeFromJSONData:data error:NULL];
    }
    return theme ?: SGRThemeLibrary().firstObject;
}

- (void)commit {
    if (!self.theme) return;
    SGRThemeSave(self.theme);
    NSMutableArray *library = [SGRThemeLibrary() mutableCopy];
    NSUInteger index = [library indexOfObjectPassingTest:^BOOL(id entry, NSUInteger idx, BOOL *stop) {
        return [((SGRTheme *)entry).themeID isEqualToString:self.theme.themeID];
    }];
    if (index == NSNotFound) [library addObject:self.theme];
    else library[index] = self.theme;
    SGRThemeSetLibrary(library);
    [NSNotificationCenter.defaultCenter postNotificationName:SGRThemeChangedNotification object:self.theme];
}

@end

#pragma mark - SGRThemeStrip

@interface SGRThemeStrip ()
@property (nonatomic, strong) UIScrollView *scroll;
@property (nonatomic, strong) NSArray<SGRTheme *> *themes;
@property (nonatomic, strong) NSMutableArray<SGRThemePreviewCardView *> *cards;
@end

@implementation SGRThemeStrip

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        _scroll = [[UIScrollView alloc] initWithFrame:self.bounds];
        _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _scroll.showsHorizontalScrollIndicator = NO;
        [self addSubview:_scroll];
        _cards = [NSMutableArray array];
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(libraryChanged:) name:SGRThemeChangedNotification object:nil];
        [self build];
    }
    return self;
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)build {
    for (SGRThemePreviewCardView *card in self.cards) [card removeFromSuperview];
    [self.cards removeAllObjects];
    self.themes = SGRThemeLibrary();
    SGRTheme *chosen = [SGRThemeSession currentTheme];
    CGFloat x = 0;
    CGFloat height = MAX(180, self.bounds.size.height);
    for (SGRTheme *theme in self.themes) {
        SGRThemePreviewCardView *card = [[SGRThemePreviewCardView alloc] initWithTheme:theme page:0];
        card.frame = CGRectMake(x, 0, 132, height);
        card.layer.cornerRadius = SGRRadiusCard;
        card.layer.cornerCurve = kCACornerCurveContinuous;
        card.layer.borderWidth = [theme.themeID isEqualToString:chosen.themeID] ? 2 : 0;
        card.layer.borderColor = SGRAccent().CGColor;
        card.clipsToBounds = YES;
        UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)];
        [card addGestureRecognizer:tap];
        card.tag = [self.themes indexOfObject:theme];
        [self.scroll addSubview:card];
        [self.cards addObject:card];
        x += 140;
    }
    self.scroll.contentSize = CGSizeMake(MAX(x, self.bounds.size.width), height);
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    NSInteger index = tap.view.tag;
    if (index >= 0 && index < (NSInteger)self.themes.count) [self pick:self.themes[index]];
}

- (void)pick:(SGRTheme *)theme {
    SGRThemeSession *session = [SGRThemeSession sessionWithTheme:theme];
    [session commit];
    [self build];
}

- (void)makeNew {
    SGRTheme *theme = [SGRTheme new];
    theme.name = @"New theme";
    SGRThemeSession *session = [SGRThemeSession sessionWithTheme:theme];
    [session commit];
    [self build];
}

- (UIMenu *)menuFor:(SGRTheme *)theme {
    __weak typeof(self) weakSelf = self;
    UIAction *duplicate = [UIAction actionWithTitle:@"Duplicate" image:[UIImage systemImageNamed:@"plus.square.on.square"] identifier:nil handler:^(__kindof UIAction *action) {
        SGRTheme *copy = [theme copy];
        copy.themeID = NSUUID.UUID.UUIDString;
        copy.name = [theme.name stringByAppendingString:@" copy"];
        [[SGRThemeSession sessionWithTheme:copy] commit];
        [weakSelf build];
    }];
    UIAction *remove = [UIAction actionWithTitle:@"Delete" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(__kindof UIAction *action) {
        NSMutableArray *library = [SGRThemeLibrary() mutableCopy];
        NSArray *doomed = [library filteredArrayUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(id entry, NSDictionary *bindings) {
            return [((SGRTheme *)entry).themeID isEqualToString:theme.themeID];
        }]];
        [library removeObjectsInArray:doomed];
        SGRThemeSetLibrary(library);
        [NSNotificationCenter.defaultCenter postNotificationName:SGRThemeChangedNotification object:nil];
        [weakSelf build];
    }];
    return [UIMenu menuWithTitle:theme.name children:@[duplicate, remove]];
}

- (NSInteger)indexOfChosen {
    SGRTheme *chosen = [SGRThemeSession currentTheme];
    NSUInteger index = [self.themes indexOfObjectPassingTest:^BOOL(SGRTheme *theme, NSUInteger idx, BOOL *stop) {
        return [theme.themeID isEqualToString:chosen.themeID];
    }];
    return index == NSNotFound ? 0 : (NSInteger)index;
}

- (void)libraryChanged:(NSNotification *)note { [self build]; }

@end

#pragma mark - SGRThemePageStrip

@interface SGRThemePageStrip ()
@property (nonatomic, strong) SGRTheme *theme;
@property (nonatomic) NSInteger page;
@property (nonatomic) CGFloat stripHeight;
@end

@implementation SGRThemePageStrip

- (instancetype)initWithTheme:(SGRTheme *)theme page:(NSInteger)page height:(CGFloat)height {
    if ((self = [super initWithFrame:CGRectMake(0, 0, 0, height)])) {
        _theme = theme;
        _page = page;
        _stripHeight = height;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:SGRThemeChangedNotification object:nil];
    }
    return self;
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)changed:(NSNotification *)note { [self setNeedsDisplay]; }

- (void)drawRect:(CGRect)rect {
    CGFloat width = self.bounds.size.width;
    NSInteger count = 8;
    CGFloat gap = 6;
    CGFloat each = (width - gap * (count - 1)) / count;
    for (NSInteger index = 0; index < count; index++) {
        UIColor *color = [self.theme colorForPage:index];
        CGRect box = CGRectMake(index * (each + gap), 0, each, self.bounds.size.height);
        UIBezierPath *path = [UIBezierPath bezierPathWithRoundedRect:box cornerRadius:MIN(8, each / 2)];
        [color setFill];
        [path fill];
        if (index == self.page) {
            [[UIColor whiteColor] setStroke];
            path.lineWidth = 2;
            [path stroke];
        }
    }
}

@end

#pragma mark - SGRThemePreviewCardView

@interface SGRThemePreviewCardView ()
@property (nonatomic, strong) SGRTheme *theme;
@property (nonatomic) NSInteger page;
@end

@implementation SGRThemePreviewCardView

- (instancetype)initWithTheme:(SGRTheme *)theme page:(NSInteger)page {
    if ((self = [super initWithFrame:CGRectZero])) {
        _theme = theme;
        _page = page;
        self.backgroundColor = [UIColor clearColor];
        self.contentMode = UIViewContentModeRedraw;
        self.userInteractionEnabled = YES;
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:) name:SGRThemeChangedNotification object:nil];
    }
    return self;
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)draw { [self setNeedsDisplay]; }
- (void)changed:(NSNotification *)note { [self setNeedsDisplay]; }

- (void)next {
    self.page = (self.page + 1) % 6;
    [self setNeedsDisplay];
}

- (void)drawRect:(CGRect)rect {
    CGRect bounds = self.bounds;
    UIColor *field = [self.theme colorForPage:self.page];
    [field setFill];
    UIRectFill(bounds);
    BOOL light = SGRThLight(field);
    UIColor *ink = light ? [UIColor blackColor] : [UIColor whiteColor];
    UIColor *soft = [ink colorWithAlphaComponent:0.55];

    // The header: a big title block and a round action.
    [ink setFill];
    UIBezierPath *title = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(10, 16, bounds.size.width * 0.55, 10) cornerRadius:3];
    [title fill];
    [[ink colorWithAlphaComponent:0.35] setFill];
    UIBezierPath *line = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(10, 32, bounds.size.width * 0.35, 6) cornerRadius:3];
    [line fill];
    [[ink colorWithAlphaComponent:0.16] setFill];
    [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(bounds.size.width - 40, 16, 28, 28)] fill];

    // A few rows.
    for (NSInteger index = 0; index < 4; index++) {
        CGFloat y = 60 + index * 30;
        [[ink colorWithAlphaComponent:0.14] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(10, y, 24, 24) cornerRadius:5] fill];
        [soft setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(42, y + 2, bounds.size.width * 0.5, 7) cornerRadius:3] fill];
        [[ink colorWithAlphaComponent:0.3] setFill];
        [[UIBezierPath bezierPathWithRoundedRect:CGRectMake(42, y + 14, bounds.size.width * 0.3, 5) cornerRadius:2.5] fill];
    }

    // The tab bar.
    [[ink colorWithAlphaComponent:0.1] setFill];
    UIRectFill(CGRectMake(0, bounds.size.height - 34, bounds.size.width, 34));
    for (NSInteger index = 0; index < 4; index++) {
        UIColor *dot = index == 0 ? SGRAccent() : [ink colorWithAlphaComponent:0.3];
        [dot setFill];
        [[UIBezierPath bezierPathWithOvalInRect:CGRectMake(16 + index * (bounds.size.width - 32) / 3.0, bounds.size.height - 24, 9, 9)] fill];
    }
}

@end
