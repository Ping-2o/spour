// The lyrics style (LyricsStyle.h): its values, the layout key it derives and the JSON a shader
// describes it in.
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRAccent.h"
#import "LyricsStyle.h"

// #RRGGBB, #RRGGBBAA, an {r,g,b,a} dictionary (0...1, or 0...255 when any is over 1), or "accent".
static UIColor *colorIn(id value) {
    if ([value isKindOfClass:NSDictionary.class]) {
        NSDictionary *parts = value;
        double red = [parts[@"r"] doubleValue], green = [parts[@"g"] doubleValue];
        double blue = [parts[@"b"] doubleValue], alpha = parts[@"a"] ? [parts[@"a"] doubleValue] : 1;
        if (red > 1 || green > 1 || blue > 1 || alpha > 1) { red /= 255; green /= 255; blue /= 255; alpha /= 255; }
        return [UIColor colorWithRed:red green:green blue:blue alpha:alpha];
    }
    NSString *text = [value isKindOfClass:NSString.class] ? [(NSString *)value lowercaseString] : nil;
    if ([text isEqualToString:@"accent"]) return SGRAccentColor() ?: UIColor.systemGreenColor;
    if ([text hasPrefix:@"#"]) {
        unsigned long long hex = 0;
        NSScanner *scanner = [NSScanner scannerWithString:[text substringFromIndex:1]];
        if (![scanner scanHexLongLong:&hex]) return nil;
        NSUInteger digits = text.length - 1;
        double alpha = digits >= 8 ? (hex & 0xff) / 255.0 : 1;
        if (digits >= 8) hex >>= 8;
        return [UIColor colorWithRed:((hex >> 16) & 0xff) / 255.0 green:((hex >> 8) & 0xff) / 255.0
                               blue:(hex & 0xff) / 255.0 alpha:alpha];
    }
    return nil;
}

static NSInteger caseIn(id value) {
    if ([value isKindOfClass:NSString.class]) {
        NSString *name = [value lowercaseString];
        if ([name hasPrefix:@"upper"]) return 1;
        if ([name hasPrefix:@"lower"]) return 2;
        return 0;
    }
    return [value isKindOfClass:NSNumber.class] ? [value integerValue] : 0;
}

static NSInteger alignIn(id value) {
    if ([value isKindOfClass:NSString.class]) {
        NSString *name = [value lowercaseString];
        if ([name isEqual:@"center"] || [name isEqual:@"centre"]) return 1;
        if ([name isEqual:@"trailing"] || [name isEqual:@"right"]) return 2;
        return 0;
    }
    return [value isKindOfClass:NSNumber.class] ? [value integerValue] : 0;
}

@implementation SGRLyricsStyle

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _identifier = @"default";
    _name = @"Default";
    _weight = 0.45;
    _tracking = 0;
    _anchor = 0.5;
    _linesBefore = 2;
    _linesAfter = 3;
    _sung = UIColor.whiteColor;
    _sungEnd = UIColor.whiteColor;
    _unsung = [UIColor.whiteColor colorWithAlphaComponent:0.45];
    _glow = SGRAccentColor() ?: UIColor.systemGreenColor;
    _translation = [UIColor.whiteColor colorWithAlphaComponent:0.7];
    _markColor = UIColor.whiteColor;
    return self;
}

- (NSString *)layoutKey {
    return [NSString stringWithFormat:@"%@|%.2f|%.2f|%ld|%ld|%ld|%ld|%.2f", self.font ?: @"", self.weight,
            self.tracking, (long)self.textCase, (long)self.align, (long)self.linesBefore,
            (long)self.linesAfter, self.anchor];
}

- (BOOL)usesAccent {
    UIColor *accent = SGRAccentColor() ?: UIColor.systemGreenColor;
    for (UIColor *color in @[self.sung ?: UIColor.clearColor, self.unsung ?: UIColor.clearColor,
                            self.glow ?: UIColor.clearColor, self.translation ?: UIColor.clearColor,
                            self.markColor ?: UIColor.clearColor]) {
        CGFloat red = 0, green = 0, blue = 0, alpha = 0, accentRed = 0, accentGreen = 0, accentBlue = 0, accentAlpha = 0;
        if ([color getRed:&red green:&green blue:&blue alpha:&alpha] &&
            [accent getRed:&accentRed green:&accentGreen blue:&accentBlue alpha:&accentAlpha] &&
            fabs(red - accentRed) < 0.01 && fabs(green - accentGreen) < 0.01 && fabs(blue - accentBlue) < 0.01) {
            return YES;
        }
    }
    return NO;
}

- (UIFont *)fontOfSize:(double)size secondary:(BOOL)secondary {
    double weight = MAX(0, MIN(1, self.weight - (secondary ? 0.15 : 0)));
    UIFont *font = self.font.length ? [UIFont fontWithName:self.font size:size] : nil;
    if (!font) {
        font = [UIFont systemFontOfSize:size weight:UIFontWeightRegular + (UIFontWeightBold - UIFontWeightRegular) * weight];
    }
    if (self.italic) {
        UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitItalic];
        if (descriptor) font = [UIFont fontWithDescriptor:descriptor size:size];
    }
    return font;
}

- (NSString *)cased:(NSString *)text {
    switch (self.textCase) {
        case 1: return text.uppercaseString;
        case 2: return text.lowercaseString;
        default: return text;
    }
}

+ (instancetype)styleWithJSON:(id)json error:(NSString **)error {
    if (![json isKindOfClass:NSDictionary.class]) {
        if (error) *error = @"This is not a lyrics style.";
        return nil;
    }
    NSDictionary *values = json;
    SGRLyricsStyle *style = [SGRLyricsStyle new];
    if ([values[@"identifier"] isKindOfClass:NSString.class]) style.identifier = values[@"identifier"];
    if ([values[@"id"] isKindOfClass:NSString.class]) style.identifier = values[@"id"];
    if ([values[@"name"] isKindOfClass:NSString.class]) style.name = values[@"name"];
    if ([values[@"font"] isKindOfClass:NSString.class]) style.font = values[@"font"];
    if ([values[@"weight"] isKindOfClass:NSNumber.class]) style.weight = [values[@"weight"] doubleValue];
    if ([values[@"tracking"] isKindOfClass:NSNumber.class]) style.tracking = [values[@"tracking"] doubleValue];
    if ([values[@"anchor"] isKindOfClass:NSNumber.class]) style.anchor = [values[@"anchor"] doubleValue];
    if ([values[@"italic"] isKindOfClass:NSNumber.class]) style.italic = [values[@"italic"] boolValue];
    if ([values[@"outline"] isKindOfClass:NSNumber.class]) style.outline = [values[@"outline"] boolValue];
    if (values[@"textCase"]) style.textCase = caseIn(values[@"textCase"]);
    if (values[@"align"]) style.align = alignIn(values[@"align"]);
    if ([values[@"linesBefore"] isKindOfClass:NSNumber.class]) style.linesBefore = [values[@"linesBefore"] integerValue];
    if ([values[@"linesAfter"] isKindOfClass:NSNumber.class]) style.linesAfter = [values[@"linesAfter"] integerValue];
    if ([values[@"fill"] isKindOfClass:NSNumber.class]) style.fill = [values[@"fill"] integerValue];
    if ([values[@"mark"] isKindOfClass:NSNumber.class]) style.mark = [values[@"mark"] integerValue];
    if ([values[@"motion"] isKindOfClass:NSDictionary.class]) style.motion = values[@"motion"];
    NSDictionary<NSString *, NSString *> *colors = @{
        @"sung": @"sung", @"sungEnd": @"sungEnd", @"unsung": @"unsung", @"glow": @"glow",
        @"translation": @"translation", @"markColor": @"markColor",
    };
    for (NSString *name in colors) {
        UIColor *color = colorIn(values[name]);
        if (color) [style setValue:color forKey:colors[name]];
    }
    return style;
}

@end
