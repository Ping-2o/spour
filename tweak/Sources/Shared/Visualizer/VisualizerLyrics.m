#import "VisualizerLyrics.h"
#import "Core/SGCore.h"
#import "Shared/Lyrics/Lyrics.h"

@implementation SGVisualizerLyricLine
- (void)dealloc { _text = nil; }
@end

@implementation SGVisualizerLyricWindow
- (void)dealloc { _texture = nil; _lines = nil; }
@end

@implementation SGVisualizerLyrics {
    id<MTLDevice> _device;
    dispatch_queue_t _queue;
    NSArray<SGKaraokeLine *> *_lines;
    SGKaraokeTiming _timing;
    NSUInteger _generation;
    SGVisualizerLyricWindow *_shown;
    NSMutableDictionary<NSNumber *, SGVisualizerLyricWindow *> *_laid;
    NSMutableSet<NSNumber *> *_laying;
    BOOL _asked, _told, _broken, _demo;
    float _shift, _copiedShift, _loop, _offset, _copiedOffset;
    NSString *_track;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    if (!(self = [super init])) return nil;
    _device = device;
    _queue = dispatch_queue_create("spotifyglass.visualizer.lyrics", DISPATCH_QUEUE_SERIAL);
    _laid = [NSMutableDictionary dictionary];
    _laying = [NSMutableSet set];
    [[NSNotificationCenter defaultCenter] addObserver:self selector:@selector(linesChanged:)
                                                 name:SGKaraokeLinesDidChangeNotification object:nil];
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    _shown = nil;
    _lines = nil;
}

- (NSString *)track { return _track; }
- (BOOL)demo { return _demo; }
- (void)setDemo:(BOOL)demo { _demo = demo; }

- (void)shiftChanged {
    _copiedShift = _shift;
    _copiedOffset = _offset;
    _generation++;
    [_laid removeAllObjects];
    _shown = nil;
}

- (void)setTrack:(NSString *)track {
    if ([_track isEqualToString:track]) return;
    _track = [track copy];
    [self loadLines];
}

- (void)linesChanged:(NSNotification *)notification {
    NSString *track = [notification.object isKindOfClass:NSString.class] ? notification.object : nil;
    if (track && _track && ![track isEqualToString:_track]) return;
    [self loadLines];
}

- (void)loadLines {
    _lines = _track.length ? SGKaraokeLinesForTrack(_track) : nil;
    _timing = SGKaraokeLinesTiming(_lines);
    _broken = _asked && !_told && !_lines.count;
    _generation++;
    [_laid removeAllObjects];
    _shown = nil;
}

- (NSInteger)lineAt:(float)time {
    if (!_lines.count) return -1;
    return SGKaraokeLeadLine(_lines, (NSInteger)llround(time * 1000));
}

static float SGWordTime(NSInteger milliseconds) {
    return milliseconds > 0 ? (float)(milliseconds / 1000.0) : 0;
}

- (void)layOut:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)_lines.count) return;
    [_laying addObject:@(index)];
    SGVisualizerLyricWindow *window = [SGVisualizerLyricWindow new];
    window.index = index;
    window.generation = _generation;
    NSInteger first = MAX(0, index - 1);
    NSInteger last = MIN((NSInteger)_lines.count, first + SGVisualizerMaxLines);
    first = MAX(0, last - SGVisualizerMaxLines);
    NSMutableArray<SGVisualizerLyricLine *> *lines = [NSMutableArray array];
    NSUInteger wordIndex = 0;
    for (NSInteger position = first; position < last; position++) {
        SGKaraokeLine *line = _lines[position];
        SGVisualizerLyricLine *laid = [SGVisualizerLyricLine new];
        laid.text = SGKaraokeLineText(line);
        laid.start = SGWordTime(line.start);
        laid.end = SGWordTime(SGKaraokeSungEnd(line));
        NSUInteger count = MIN(line.words.count, (NSUInteger)24);
        laid.count = count;
        NSUInteger location = 0;
        for (NSUInteger word = 0; word < count; word++) {
            SGKaraokeWord *source = line.words[word];
            NSString *text = source.text ?: @"";
            laid->ranges[word] = NSMakeRange(location, text.length);
            laid->starts[word] = SGWordTime(source.start);
            laid->ends[word] = SGWordTime(source.end);
            if (wordIndex < SGVisualizerMaxWords) window->words[wordIndex++] = (SGVisualizerWordTime){ laid->starts[word], laid->ends[word] };
            location += text.length + (word + 1 < count ? 1 : 0);
        }
        [lines addObject:laid];
    }
    window.lines = lines;
    _laid[@(index)] = window;
    [_laying removeObject:@(index)];
}

- (void)fill:(const SGVisualizerFrame *)frame {
    if (!_device || !_shown || !_shown.lines.count) return;
    CGFloat width = frame && frame->size.x > 1 ? frame->size.x : 320;
    CGFloat height = frame && frame->size.y > 1 ? frame->size.y : 160;
    CGFloat scale = 2;
    CGSize size = CGSizeMake(width * scale, height * scale);
    UIGraphicsBeginImageContextWithOptions(size, NO, 1);
    CGContextRef context = UIGraphicsGetCurrentContext();
    if (!context) { UIGraphicsEndImageContext(); return; }
    CGContextScaleCTM(context, scale, scale);
    CGFloat lineHeight = height / SGVisualizerMaxLines;
    NSInteger first = MAX(0, _shown.index - 1);
    NSInteger last = MIN((NSInteger)_lines.count, first + SGVisualizerMaxLines);
    first = MAX(0, last - SGVisualizerMaxLines);
    for (NSUInteger index = 0; index < _shown.lines.count; index++) {
        SGVisualizerLyricLine *line = _shown.lines[index];
        BOOL current = (_shown.index - first) == (NSInteger)index;
        UIFont *font = [UIFont systemFontOfSize:current ? 20 : 15 weight:current ? UIFontWeightBold : UIFontWeightMedium];
        UIColor *color = [UIColor colorWithWhite:1 alpha:current ? 1 : 0.4];
        CGRect rect = CGRectMake(12, index * lineHeight + (lineHeight - font.lineHeight) / 2, width - 24, font.lineHeight);
        [line.text ?: @"" drawInRect:rect withAttributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: color}];
    }
    CGImageRef image = CGBitmapContextCreateImage(context);
    UIGraphicsEndImageContext();
    if (!image) return;
    NSUInteger bytesPerRow = (NSUInteger)size.width * 4;
    NSMutableData *pixels = [NSMutableData dataWithLength:bytesPerRow * (NSUInteger)size.height];
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef reader = CGBitmapContextCreate(pixels.mutableBytes, (size_t)size.width, (size_t)size.height, 8,
                                               bytesPerRow, space, kCGImageAlphaPremultipliedLast | kCGBitmapByteOrder32Big);
    CGColorSpaceRelease(space);
    CGContextDrawImage(reader, CGRectMake(0, 0, size.width, size.height), image);
    CGContextRelease(reader);
    CGImageRelease(image);
    if (!_shown.texture || _shown.texture.width != (NSUInteger)size.width || _shown.texture.height != (NSUInteger)size.height) {
        MTLTextureDescriptor *descriptor = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
            width:(NSUInteger)size.width height:(NSUInteger)size.height mipmapped:NO];
        descriptor.usage = MTLTextureUsageShaderRead;
        descriptor.storageMode = MTLStorageModeShared;
        _shown.texture = [_device newTextureWithDescriptor:descriptor];
    }
    [_shown.texture replaceRegion:MTLRegionMake2D(0, 0, (NSUInteger)size.width, (NSUInteger)size.height)
                      mipmapLevel:0 withBytes:pixels.bytes bytesPerRow:bytesPerRow];
}

- (void)show:(SGVisualizerLyricWindow *)window frame:(const SGVisualizerFrame *)frame {
    if (window && window.generation == _generation) _shown = window;
}

- (float)repeatAt:(float)time {
    if (_loop <= 0) return time;
    return fmodf(MAX(time, 0), _loop);
}

- (BOOL)singing:(const SGVisualizerFrame *)frame {
    if (!_shown || !frame) return NO;
    float time = frame->position + _copiedShift + _copiedOffset;
    for (SGVisualizerLyricLine *line in _shown.lines) {
        if (time >= line.start && (line.end <= 0 || time <= line.end)) return YES;
    }
    return NO;
}

- (double)middle {
    if (!_shown.lines.count) return 0;
    NSInteger first = MAX(0, _shown.index - 1);
    NSInteger last = MIN((NSInteger)_lines.count, first + SGVisualizerMaxLines);
    first = MAX(0, last - SGVisualizerMaxLines);
    NSUInteger current = MIN((NSUInteger)MAX(_shown.index - first, 0), _shown.lines.count - 1);
    SGVisualizerLyricLine *line = _shown.lines[current];
    return line.end > line.start ? (line.start + line.end) / 2.0 : line.start;
}

- (SGVisualizerLyricWindow *)step:(const SGVisualizerFrame *)frame dt:(double)dt hidden:(BOOL)hidden {
    if (!_lines.count) return nil;
    float time = frame ? frame->position : 0;
    time = [self repeatAt:time + _shift + _offset];
    NSInteger index = [self lineAt:time];
    if (index < 0) index = 0;
    SGVisualizerLyricWindow *window = _laid[@(index)];
    if (!window) {
        [self layOut:index];
        window = _laid[@(index)];
    }
    if (!hidden) {
        [self show:window frame:frame];
        [self fill:frame];
    }
    return _shown ?: window;
}
@end
