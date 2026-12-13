#import "VisualizerText.h"
#import "Core/SGCore.h"

@implementation SGVisualizerLabelRow
@end

static NSString *SGString(const char *text) {
    return text ? [NSString stringWithUTF8String:text] : @"";
}

@implementation SGVisualizerLabels {
    id<MTLDevice> _device;
    id<MTLTexture> _texture;
    NSArray<SGShaderText *> *_texts;
    NSArray<SGVisualizerLabelRow *> *_rows;
    NSString *_context, *_track;
    NSString *_lines;
    SGVisualizerInputs _inputs;
    BOOL _dirty, _hasInputs;
    CGSize _drawnSize;
    NSMutableArray<NSString *> *_staged;
    UIFont *_stagedFont;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device texts:(NSArray<SGShaderText *> *)texts {
    if (!(self = [super init])) return nil;
    _device = device;
    _texts = texts ?: @[];
    _staged = [NSMutableArray array];
    NSMutableArray *rows = [NSMutableArray array];
    for (SGShaderText *text in _texts) {
        SGVisualizerLabelRow *row = [SGVisualizerLabelRow new];
        row.text = text;
        row.tokens = [self tokensOf:text.pattern];
        row.font = [self fontFor:text];
        [rows addObject:row];
    }
    _rows = rows;
    _dirty = YES;
    return self;
}

- (id<MTLTexture>)texture { return _texture; }

- (NSArray<SGVisualizerLabelRow *> *)rows { return _rows; }
- (void)setRows:(NSArray<SGVisualizerLabelRow *> *)rows { _rows = [rows copy]; _dirty = YES; }

- (NSString *)context { return _context; }
- (void)setContext:(NSString *)context {
    if ([_context isEqualToString:context]) return;
    _context = [context copy];
    _dirty = YES;
}

- (NSString *)track { return _track; }
- (void)setTrack:(NSString *)track {
    if ([_track isEqualToString:track]) return;
    _track = [track copy];
    _dirty = YES;
}

- (NSArray<NSString *> *)tokensOf:(NSString *)pattern {
    NSMutableArray *tokens = [NSMutableArray array];
    NSRange open = [pattern rangeOfString:@"{"];
    while (open.location != NSNotFound) {
        NSRange close = [pattern rangeOfString:@"}" options:0 range:NSMakeRange(NSMaxRange(open), pattern.length - NSMaxRange(open))];
        if (close.location == NSNotFound) break;
        [tokens addObject:[pattern substringWithRange:NSMakeRange(open.location + 1, close.location - open.location - 1)]];
        open = [pattern rangeOfString:@"{" options:0 range:NSMakeRange(NSMaxRange(close), pattern.length - NSMaxRange(close))];
    }
    return tokens;
}

- (UIFont *)systemFont:(double)size {
    return [UIFont systemFontOfSize:MAX(size, 1)];
}

- (UIFont *)fontFor:(SGShaderText *)text {
    double size = text.size > 0 ? text.size : 12;
    NSString *family = text.font;
    if (family.length) {
        UIFont *font = [UIFont fontWithName:family size:size];
        if (font) return font;
    }
    UIFont *font = [self systemFont:size];
    if (text.weight > 0 && text.weight != UIFontWeightRegular) {
        font = [UIFont systemFontOfSize:size weight:(UIFontWeight)text.weight];
    }
    return font;
}

- (void)followLines {
    for (SGVisualizerLabelRow *row in _rows) {
        if ([row.text.identifier.lowercaseString containsString:@"lyric"]) row.shown = _lines;
    }
    _dirty = YES;
}

- (void)inputs:(const SGVisualizerInputs *)inputs frame:(const SGVisualizerFrame *)frame {
    if (inputs) { _inputs = *inputs; _hasInputs = YES; }
    _lines = inputs && inputs->lines ? SGString(inputs->lines) : _lines;
    for (SGVisualizerLabelRow *row in _rows) {
        NSString *shown = [self resolve:row.text.pattern frame:frame];
        if (![row.shown isEqualToString:shown]) { row.shown = shown; _dirty = YES; }
        row.chars = shown.length;
    }
}

static NSString *SGClockString(long long seconds) {
    if (seconds < 0) seconds = 0;
    return [NSString stringWithFormat:@"%lld:%02lld", seconds / 60, seconds % 60];
}

- (NSString *)value:(NSInteger)token frame:(const SGVisualizerFrame *)frame lyric:(NSInteger)lyric {
    long long position = frame ? (long long)frame->position : _inputs.elapsed;
    long long duration = frame ? (long long)frame->duration : _inputs.duration;
    switch (token) {
        case 0: return SGString(_inputs.title);
        case 1: return SGString(_inputs.artist);
        case 2: return SGString(_inputs.album);
        case 3: return _context.length ? _context : SGString(_inputs.context);
        case 4: return _lines.length ? _lines : SGString(_inputs.lines);
        case 5: return SGClockString(position);
        case 6: return SGClockString(duration - position);
        case 7: return SGClockString(duration);
        case 8: return [NSString stringWithFormat:@"%lld%%", duration > 0 ? position * 100 / duration : 0];
        case 9: return [NSString stringWithFormat:@"%lld", _inputs.bpm];
        case 10: return [NSString stringWithFormat:@"%lld", _inputs.key];
        case 11: return lyric >= 0 ? [NSString stringWithFormat:@"%ld", (long)lyric] : @"";
        case 12: return [NSString stringWithFormat:@"%lld", position / 60];
        default: return @"";
    }
}

- (NSString *)resolve:(NSString *)pattern frame:(const SGVisualizerFrame *)frame {
    if (!pattern.length) return @"";
    NSMutableString *out = [pattern mutableCopy];
    NSDictionary<NSString *, NSNumber *> *tokens = @{
        @"title": @0, @"artist": @1, @"album": @2, @"context": @3, @"lines": @4, @"elapsed": @5,
        @"remaining": @6, @"duration": @7, @"progress": @8, @"bpm": @9, @"key": @10, @"lyric": @11,
        @"minute": @12,
    };
    for (NSString *token in tokens) {
        NSString *needle = [NSString stringWithFormat:@"{%@}", token];
        NSInteger index = tokens[token].integerValue;
        NSRange range = [out rangeOfString:needle];
        while (range.location != NSNotFound) {
            NSString *value = [self value:index frame:frame lyric:frame ? (NSInteger)frame->lyricIndex : -1];
            [out replaceCharactersInRange:range withString:value ?: @""];
            range = [out rangeOfString:needle];
        }
    }
    NSDateFormatter *formatter = [NSDateFormatter new];
    for (NSString *token in @[@"time", @"date"]) {
        NSString *needle = [NSString stringWithFormat:@"{%@}", token];
        formatter.dateFormat = [token isEqualToString:@"time"] ? @"HH:mm" : @"MMM d";
        NSRange range = [out rangeOfString:needle];
        while (range.location != NSNotFound) {
            [out replaceCharactersInRange:range withString:[formatter stringFromDate:NSDate.date]];
            range = [out rangeOfString:needle];
        }
    }
    return out;
}

- (void)draw:(NSString *)string font:(UIFont *)font {
    if (!string) return;
    [_staged addObject:string];
    _stagedFont = font ?: [self systemFont:12];
    _dirty = YES;
}

- (void)encodeUploads:(id<MTLCommandBuffer>)buffer {
    // Uploads are CPU-side replaceRegion calls in fill:, so a command buffer has nothing to encode.
}

- (void)fill:(const SGVisualizerFrame *)frame pixelsPerPoint:(float)scale {
    if (!_device) return;
    CGFloat width = frame && frame->size.x > 0 ? frame->size.x : 320;
    CGFloat lineHeight = 0;
    for (SGVisualizerLabelRow *row in _rows) lineHeight = MAX(lineHeight, row.font.lineHeight);
    if (lineHeight <= 0) lineHeight = 16;
    CGFloat height = MAX(1, lineHeight * _rows.count);
    CGSize size = CGSizeMake(MAX(1, width * scale), MAX(1, height * scale));
    if (!_dirty && CGSizeEqualToSize(size, _drawnSize) && _texture) return;
    _drawnSize = size;

    NSMutableData *pixels = [NSMutableData dataWithLength:(NSUInteger)(size.width * size.height * 4)];
    UIGraphicsBeginImageContextWithOptions(size, NO, 1);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (!context) { UIGraphicsEndImageContext(); return; }
    CGContextScaleCTM(context, scale, scale);
    CGContextSetTextMatrix(context, CGAffineTransformIdentity);
    CGFloat y = 0;
    for (SGVisualizerLabelRow *row in _rows) {
        NSString *shown = row.shown ?: @"";
        UIFont *font = row.font ?: [self systemFont:12];
        row.width = [shown sizeWithAttributes:@{NSFontAttributeName: font}].width;
        [shown drawInRect:CGRectMake(0, y + (lineHeight - font.lineHeight) / 2, width, font.lineHeight)
          withAttributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: UIColor.whiteColor}];
        row.drawn = YES;
        y += lineHeight;
    }
    for (NSString *string in _staged) {
        [string drawInRect:CGRectMake(0, y, width, lineHeight)
            withAttributes:@{NSFontAttributeName: _stagedFont ?: [self systemFont:12], NSForegroundColorAttributeName: UIColor.whiteColor}];
    }
    [_staged removeAllObjects];

    CGImageRef image = CGBitmapContextCreateImage(context);
    UIGraphicsEndImageContext();
    if (!image) return;
    NSUInteger bytesPerRow = (NSUInteger)(size.width * 4);
    void *bytes = pixels.mutableBytes;
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef reader = CGBitmapContextCreate(bytes, (size_t)size.width, (size_t)size.height, 8, bytesPerRow, space,
                                               kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    if (reader) {
        CGContextDrawImage(reader, CGRectMake(0, 0, size.width, size.height), image);
        CGContextRelease(reader);
    }
    CGImageRelease(image);

    if (!_texture || _texture.width != (NSUInteger)size.width || _texture.height != (NSUInteger)size.height) {
        MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
            width:(NSUInteger)size.width height:(NSUInteger)size.height mipmapped:NO];
        descriptor.usage = MTLTextureUsageShaderRead;
        descriptor.storageMode = MTLStorageModeShared;
        _texture = [_device newTextureWithDescriptor:descriptor];
    }
    if (_texture) {
        [_texture replaceRegion:MTLRegionMake2D(0, 0, (NSUInteger)size.width, (NSUInteger)size.height)
                    mipmapLevel:0 withBytes:bytes bytesPerRow:bytesPerRow];
    }
    _dirty = NO;
}
@end
