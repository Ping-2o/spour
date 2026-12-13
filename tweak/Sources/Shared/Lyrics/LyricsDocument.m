// The lyrics document, its manifest and the typesetter that lays a line out (LyricsDocument.h).
// The rendering half of Chroma's pipeline (SGLyrProgram and SGLyrRenderer) is its Metal shader path
// and belongs to the shader slice; everything here is plain text and Core Text.
#import "LyricsDocument.h"
#import "Lyrics.h"
#import <CoreText/CoreText.h>

#pragma mark - Reading values out of JSON

static NSString *stringIn(id value) {
    return [value isKindOfClass:NSString.class] ? value : nil;
}

static double doubleIn(id value, double fallback) {
    return [value isKindOfClass:NSNumber.class] ? [value doubleValue] : fallback;
}

static NSInteger intIn(id value, NSInteger fallback) {
    return [value isKindOfClass:NSNumber.class] ? [value integerValue] : fallback;
}

static BOOL boolIn(id value, BOOL fallback) {
    return [value isKindOfClass:NSNumber.class] ? [value boolValue] : fallback;
}

static NSString *oneOf(id value, NSArray<NSString *> *names) {
    NSString *text = stringIn(value);
    return text && [names containsObject:text.lowercaseString] ? text.lowercaseString : nil;
}

static NSInteger textCaseIn(id value) {
    NSString *name = oneOf(value, @[@"upper", @"uppercase", @"lower", @"lowercase", @"none", @"as"]);
    if ([name hasPrefix:@"upper"]) return 1;
    if ([name hasPrefix:@"lower"]) return 2;
    return intIn(value, 0);
}

static NSInteger alignIn(id value) {
    NSString *name = oneOf(value, @[@"leading", @"left", @"center", @"centre", @"trailing", @"right"]);
    if ([name isEqual:@"center"] || [name isEqual:@"centre"]) return 1;
    if ([name isEqual:@"trailing"] || [name isEqual:@"right"]) return 2;
    if ([name isEqual:@"leading"] || [name isEqual:@"left"]) return 0;
    return intIn(value, 0);
}

// A manifest's uses: a bit per part, written as an array of names or as a number.
static NSUInteger usesIn(id value) {
    if ([value isKindOfClass:NSArray.class]) {
        NSArray<NSString *> *names = @[@"lyrics", @"pronunciation", @"backing", @"backingPronunciation", @"translation"];
        NSUInteger uses = 0;
        for (id name in value) {
            NSUInteger index = [names indexOfObject:[stringIn(name) lowercaseString] ?: @""];
            if (index != NSNotFound) uses |= 1 << index;
        }
        return uses;
    }
    return (NSUInteger)intIn(value, 0);
}

#pragma mark - Word

@implementation SGLyrWord
+ (instancetype)wordWithText:(NSString *)text start:(double)start end:(double)end {
    SGLyrWord *word = [SGLyrWord new];
    word.text = text;
    word.start = start;
    word.end = end;
    return word;
}
@end

#pragma mark - Line

@implementation SGLyrText
- (NSArray<SGLyrWord *> *)wordsForPart:(SGLyrPart)part {
    switch (part) {
        case SGLyrPartLyrics: return self.words;
        case SGLyrPartPronunciation: return self.pronunciation;
        case SGLyrPartBacking: return self.backing;
        case SGLyrPartBackingPronunciation: return self.backingPronunciation;
        case SGLyrPartTranslation:
            if (!self.translation.length) return nil;
            return @[[SGLyrWord wordWithText:self.translation start:self.start end:self.end]];
        case SGLyrPartCount: break;
    }
    return nil;
}
@end

#pragma mark - Parameter

@implementation SGLyrParam
+ (instancetype)paramWithJSON:(id)json {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    SGLyrParam *param = [SGLyrParam new];
    param.identifier = stringIn(json[@"identifier"]) ?: stringIn(json[@"id"]);
    param.label = stringIn(json[@"label"]) ?: param.identifier;
    NSString *type = [stringIn(json[@"type"]) lowercaseString];
    if ([type isEqual:@"toggle"] || [type isEqual:@"switch"] || [type isEqual:@"bool"]) param.type = SGLyrParamToggle;
    else if ([type isEqual:@"color"] || [type isEqual:@"colour"]) param.type = SGLyrParamColor;
    else if ([type isEqual:@"choice"] || [type isEqual:@"enum"]) param.type = SGLyrParamChoice;
    else param.type = (SGLyrParamType)intIn(json[@"type"], SGLyrParamNumber);
    param.minimum = doubleIn(json[@"minimum"], 0);
    param.maximum = doubleIn(json[@"maximum"], 1);
    param.step = doubleIn(json[@"step"], 0);
    param.defaultValue = json[@"default"] ?: json[@"defaultValue"];
    param.slot = (NSUInteger)intIn(json[@"slot"], 0);
    return param.identifier.length ? param : nil;
}

- (id)fitted:(id)value {
    switch (self.type) {
        case SGLyrParamNumber: {
            double number = [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0;
            if (self.maximum > self.minimum) number = MIN(MAX(number, self.minimum), self.maximum);
            if (self.step > 0) number = self.minimum + round((number - self.minimum) / self.step) * self.step;
            return @(number);
        }
        case SGLyrParamToggle:
            return @([value respondsToSelector:@selector(boolValue)] ? [value boolValue] : NO);
        case SGLyrParamColor:
        case SGLyrParamChoice:
            return value ?: self.defaultValue;
    }
    return value;
}
@end

#pragma mark - Manifest

@implementation SGLyrManifest
+ (id)parse:(id)json problem:(NSString **)problem {
    id root = json;
    if ([json isKindOfClass:NSData.class]) {
        root = [NSJSONSerialization JSONObjectWithData:json options:0 error:NULL];
    } else if ([json isKindOfClass:NSString.class]) {
        NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
        root = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    }
    if (![root isKindOfClass:NSDictionary.class]) {
        if (problem) *problem = @"This is not a lyrics manifest.";
        return nil;
    }
    return root;
}

+ (instancetype)manifestWithJSON:(id)json problem:(NSString **)problem {
    id root = [self parse:json problem:problem];
    if (!root) return nil;
    SGLyrManifest *manifest = [SGLyrManifest new];
    manifest.name = stringIn(root[@"name"]) ?: @"Lyrics";
    manifest.summary = stringIn(root[@"summary"]) ?: @"";
    manifest.family = stringIn(root[@"family"]) ?: stringIn(root[@"font"]);
    manifest.fps = doubleIn(root[@"fps"], 60);
    manifest.backgroundScale = doubleIn(root[@"backgroundScale"], 1);
    manifest.weight = doubleIn(root[@"weight"], 0.4);
    manifest.tracking = doubleIn(root[@"tracking"], 0);
    manifest.size = doubleIn(root[@"size"], 20);
    manifest.lineHeight = doubleIn(root[@"lineHeight"], 1.2);
    manifest.spacing = doubleIn(root[@"spacing"], 0.3);
    manifest.pad = doubleIn(root[@"pad"], 0);
    manifest.italic = boolIn(root[@"italic"], NO);
    manifest.backgroundRequired = boolIn(root[@"backgroundRequired"], NO) || boolIn(root[@"background"], NO);
    manifest.animated = boolIn(root[@"animated"], YES);
    manifest.textCase = textCaseIn(root[@"textCase"]);
    manifest.align = alignIn(root[@"align"]);
    manifest.uses = usesIn(root[@"uses"]);
    NSMutableArray<SGLyrParam *> *params = [NSMutableArray array];
    for (id entry in [root[@"params"] isKindOfClass:NSArray.class] ? root[@"params"] : @[]) {
        SGLyrParam *param = [SGLyrParam paramWithJSON:entry];
        if (param) [params addObject:param];
    }
    manifest.params = params;
    manifest.images = [root[@"images"] isKindOfClass:NSArray.class] ? root[@"images"] : @[];
    return manifest;
}

- (void)slots:(NSUInteger *)slots values:(NSArray **)values {
    NSMutableArray *list = [NSMutableArray arrayWithCapacity:self.params.count];
    for (NSUInteger index = 0; index < self.params.count; index++) {
        SGLyrParam *param = self.params[index];
        if (slots) slots[index] = param.slot;
        [list addObject:[param fitted:param.defaultValue]];
    }
    if (values) *values = list;
}
@end

#pragma mark - Box

@interface SGLyrBox ()
@property (nonatomic) double height, inkX0, inkX1, align;
@property (nonatomic) NSUInteger parts;
@property (nonatomic) BOOL isBreak;
@end

@implementation SGLyrBox {
    NSMutableData *_wordData, *_rowData;
    NSMutableArray<NSString *> *_textList;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _wordData = [NSMutableData data];
    _rowData = [NSMutableData data];
    _textList = [NSMutableArray array];
    _inkX0 = CGFLOAT_MAX;
    _inkX1 = 0;
    return self;
}

- (NSUInteger)wordCount { return _wordData.length / sizeof(SGLyrWordEntry); }
- (NSUInteger)rowCount { return _rowData.length / sizeof(SGLyrRowEntry); }
- (SGLyrWordEntry *)words { return (SGLyrWordEntry *)_wordData.bytes; }
- (SGLyrWordEntry *)mutableWords { return (SGLyrWordEntry *)_wordData.mutableBytes; }
- (SGLyrRowEntry *)rows { return (SGLyrRowEntry *)_rowData.bytes; }
- (NSArray<NSString *> *)texts { return _textList; }

- (void)addWord:(SGLyrWordEntry)word text:(NSString *)text {
    [_wordData appendBytes:&word length:sizeof(word)];
    [_textList addObject:text ?: @""];
    _parts |= 1 << (NSUInteger)MAX(0, word.part);
}

- (void)addRow:(SGLyrRowEntry)row {
    [_rowData appendBytes:&row length:sizeof(row)];
}

- (void)growToHeight:(double)height {
    self.height = MAX(self.height, height);
    if (_wordData.length) {
        SGLyrWordEntry *words = self.words;
        for (NSUInteger index = 0; index < self.wordCount; index++) {
            _inkX0 = MIN(_inkX0, words[index].x);
            _inkX1 = MAX(_inkX1, words[index].x + words[index].width);
        }
    }
}
@end

#pragma mark - Typesetter

@interface SGLyrTypesetter ()
- (void)closeRowIn:(SGLyrBox *)box first:(NSUInteger)first height:(double)height
            ascent:(double)ascent descent:(double)descent align:(double)align
       rightToLeft:(BOOL)rightToLeft;
@end

@implementation SGLyrTypesetter {
    NSMutableDictionary<NSNumber *, UIFont *> *_fonts;
}

- (instancetype)initWithManifest:(SGLyrManifest *)manifest em:(double)em width:(double)width
                          order:(NSArray<NSNumber *> *)order backing:(double)backing {
    if (!(self = [super init])) return nil;
    _manifest = manifest;
    _em = em;
    _width = width;
    _order = order.count ? order : @[@(SGLyrPartLyrics), @(SGLyrPartPronunciation), @(SGLyrPartBacking), @(SGLyrPartTranslation)];
    _backing = backing > 0 ? backing : 0.7;
    _fonts = [NSMutableDictionary dictionary];
    _key = [NSString stringWithFormat:@"%@|%.1f|%.1f|%@", manifest.name, em, width, [_order componentsJoinedByString:@","]];
    return self;
}

- (double)breakHeight {
    return MAX(self.em, self.em * self.manifest.lineHeight * 0.8);
}

- (UIFont *)fontOfSize:(double)size secondary:(BOOL)secondary {
    NSNumber *key = @(round(size * 100) * 2 + (secondary ? 1 : 0));
    UIFont *font = _fonts[key];
    if (font) return font;
    double weight = MAX(0, MIN(1, self.manifest.weight));
    NSString *family = self.manifest.family;
    if (family.length) {
        font = [UIFont fontWithName:family size:size];
        if (font && self.manifest.italic) {
            UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitItalic];
            if (descriptor) font = [UIFont fontWithDescriptor:descriptor size:size];
        }
    }
    if (!font) {
        font = [UIFont systemFontOfSize:size weight:UIFontWeightRegular + (UIFontWeightBold - UIFontWeightRegular) * weight];
        if (self.manifest.italic) {
            UIFontDescriptor *descriptor = [font.fontDescriptor fontDescriptorWithSymbolicTraits:UIFontDescriptorTraitItalic];
            if (descriptor) font = [UIFont fontWithDescriptor:descriptor size:size];
        }
    }
    _fonts[key] = font;
    return font;
}

- (NSString *)cased:(NSString *)text {
    switch (self.manifest.textCase) {
        case 1: return text.uppercaseString;
        case 2: return text.lowercaseString;
        default: return text;
    }
}

- (double)advance:(NSString *)text size:(double)size secondary:(BOOL)secondary {
    if (!text.length) return 0;
    UIFont *font = [self fontOfSize:size secondary:secondary];
    NSDictionary *attributes = @{NSFontAttributeName: font, NSKernAttributeName: @(self.manifest.tracking)};
    NSAttributedString *string = [[NSAttributedString alloc] initWithString:text attributes:attributes];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)string);
    double width = CTLineGetTypographicBounds(line, NULL, NULL, NULL);
    CFRelease(line);
    return width;
}

- (double)shareOf:(SGLyrPart)part {
    switch (part) {
        case SGLyrPartLyrics: return 1;
        case SGLyrPartPronunciation: return 0.6;
        case SGLyrPartBacking: return self.backing;
        case SGLyrPartBackingPronunciation: return self.backing * 0.6;
        case SGLyrPartTranslation: return 0.7;
        case SGLyrPartCount: break;
    }
    return 1;
}

- (double)gapForSpacing:(double)spacing {
    return MAX(0, spacing) * self.em;
}

- (double)rowAlignFor:(double)align rightToLeft:(BOOL)rightToLeft {
    double share = MAX(0, MIN(1, align));
    return rightToLeft ? 1 - share : share;
}

- (void)flow:(NSArray<SGLyrWord *> *)words part:(SGLyrPart)part lineStart:(double)lineStart
 untimedUntil:(double)untimedUntil into:(SGLyrBox *)box align:(double)align
 rightToLeft:(BOOL)rightToLeft estimated:(BOOL)estimated {
    if (!words.count) return;
    BOOL secondary = part != SGLyrPartLyrics;
    double size = self.em * [self shareOf:part];
    UIFont *font = [self fontOfSize:size secondary:secondary];
    double rowHeight = font.lineHeight * MAX(0.8, self.manifest.lineHeight);
    double space = [self gapForSpacing:self.manifest.spacing];
    double x = 0;
    NSUInteger rowFirst = box.wordCount;
    NSUInteger untimed = 0;
    for (SGLyrWord *word in words) if (word.end <= word.start) untimed++;
    double untimedShare = untimed ? MAX(0, untimedUntil - lineStart) / untimed : 0;
    double untimedAt = lineStart;
    NSUInteger index = 0;
    for (SGLyrWord *word in words) {
        NSString *text = [self cased:word.text ?: @""];
        double advance = [self advance:text size:size secondary:secondary];
        double gap = index && !word.joined ? space : 0;
        if (x > 0 && x + gap + advance > self.width) {
            [self closeRowIn:box first:rowFirst height:rowHeight ascent:font.ascender
                      descent:-font.descender align:align rightToLeft:rightToLeft];
            x = 0;
            gap = 0;
            rowFirst = box.wordCount;
        }
        x += gap;
        SGLyrWordEntry entry = {0};
        entry.x = x;
        entry.y = box.height;
        entry.width = advance;
        entry.height = rowHeight;
        entry.advance = advance;
        double start = word.start, end = word.end;
        if (end <= start) {
            start = untimedAt;
            end = estimated ? untimedAt + untimedShare : untimedAt;
            untimedAt += untimedShare;
        }
        entry.start = llround(start * 1000);
        entry.end = llround(end * 1000);
        entry.part = part;
        entry.index = (long)index;
        entry.joined = word.joined;
        [box addWord:entry text:text];
        x += advance;
        index++;
    }
    if (box.wordCount > rowFirst) {
        [self closeRowIn:box first:rowFirst height:rowHeight ascent:font.ascender
                  descent:-font.descender align:align rightToLeft:rightToLeft];
    }
}

- (void)closeRowIn:(SGLyrBox *)box first:(NSUInteger)first height:(double)height
            ascent:(double)ascent descent:(double)descent align:(double)align
       rightToLeft:(BOOL)rightToLeft {
    SGLyrWordEntry *words = box.mutableWords;
    NSUInteger count = box.wordCount;
    double rowWidth = words[count - 1].x + words[count - 1].width;
    double offset = (self.width - rowWidth) * [self rowAlignFor:align rightToLeft:rightToLeft];
    double rowY = words[first].y;
    for (NSUInteger index = first; index < count; index++) {
        double local = words[index].x;
        if (rightToLeft) local = rowWidth - (local + words[index].width);
        words[index].x = offset + local;
    }
    SGLyrRowEntry row = {0};
    row.x = offset;
    row.y = rowY;
    row.width = rowWidth;
    row.ascent = ascent;
    row.descent = descent;
    row.index = (long)box.rowCount;
    row.firstWord = (long)first;
    row.wordCount = (long)(count - first);
    [box addRow:row];
    [box growToHeight:rowY + height + [self gapForSpacing:self.manifest.spacing]];
}

- (SGLyrBox *)boxFor:(SGLyrText *)text {
    SGLyrBox *box = [SGLyrBox new];
    if (text.isBreak) {
        box.isBreak = YES;
        [box growToHeight:self.breakHeight];
        return box;
    }
    for (NSNumber *number in self.order) {
        SGLyrPart part = (SGLyrPart)number.integerValue;
        NSArray<SGLyrWord *> *words = [text wordsForPart:part];
        if (!words.count) continue;
        [self flow:words part:part lineStart:text.start untimedUntil:text.end into:box
             align:self.manifest.align rightToLeft:NO estimated:text.estimated];
    }
    box.align = [self rowAlignFor:self.manifest.align rightToLeft:NO];
    return box;
}
@end

#pragma mark - Karaoke lines as a document

static NSArray<SGLyrWord *> *wordsFromKaraoke(NSArray<SGKaraokeWord *> *words) {
    if (!words.count) return nil;
    NSMutableArray<SGLyrWord *> *out = [NSMutableArray arrayWithCapacity:words.count];
    for (SGKaraokeWord *word in words) {
        SGLyrWord *converted = [SGLyrWord wordWithText:word.text start:word.start / 1000.0 end:word.end / 1000.0];
        converted.joined = word.joined;
        [out addObject:converted];
    }
    return out;
}

NSArray<SGLyrText *> *SGLyrTextsFromKaraokeLines(NSArray<SGKaraokeLine *> *lines) {
    NSMutableArray<SGLyrText *> *out = [NSMutableArray arrayWithCapacity:lines.count];
    for (SGKaraokeLine *line in lines) {
        SGLyrText *text = [SGLyrText new];
        text.words = wordsFromKaraoke(line.words);
        text.pronunciation = wordsFromKaraoke(line.pronunciation.words);
        text.backing = wordsFromKaraoke(line.backing.words);
        text.backingPronunciation = wordsFromKaraoke(line.backing.pronunciation.words);
        text.translation = line.translation;
        text.start = line.start / 1000.0;
        text.end = line.end / 1000.0;
        text.estimated = line.timing == SGKaraokeTimingLine;
        text.side = line.align == SGKaraokeAlignTrailing;
        NSString *plain = SGKaraokeLineText(line);
        text.isBreak = plain.length == 0 || [plain isEqualToString:@"♪"];
        [out addObject:text];
    }
    return out;
}

SGLyrManifest *SGLyrDefaultManifest(void) {
    SGLyrManifest *manifest = [SGLyrManifest new];
    manifest.name = @"Default";
    manifest.summary = @"The lyrics drawn word by word.";
    manifest.weight = 0.45;
    manifest.lineHeight = 1.15;
    manifest.spacing = 0.35;
    manifest.align = 1;
    manifest.uses = (1 << SGLyrPartLyrics) | (1 << SGLyrPartPronunciation) | (1 << SGLyrPartTranslation);

    SGLyrParam *glow = [SGLyrParam new];
    glow.identifier = @"glowColor";
    glow.label = @"Glow colour";
    glow.type = SGLyrParamColor;
    glow.defaultValue = @"#FFFFFF";
    glow.slot = 0;

    SGLyrParam *wave = [SGLyrParam new];
    wave.identifier = @"waveAmount";
    wave.label = @"Wave amount";
    wave.type = SGLyrParamNumber;
    wave.minimum = 0;
    wave.maximum = 1;
    wave.step = 0.05;
    wave.defaultValue = @0.3;
    wave.slot = 1;

    manifest.params = @[glow, wave];
    manifest.images = @[];
    return manifest;
}
