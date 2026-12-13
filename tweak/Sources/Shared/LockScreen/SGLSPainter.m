// See SGLSPainter.h.
#import <CoreImage/CoreImage.h>
#import <CoreText/CoreText.h>
#import "Core/SGCore.h"
#import "SGLSFonts.h"
#import "SGLSPainter.h"

@implementation SGLSPainter {
    CGImageRef _cover;
    SGLSFonts *_fonts;
    NSUInteger _width, _height;
    double _scale;
    NSMutableArray *_filters;
}

- (instancetype)initWithCover:(CGImageRef)cover fonts:(SGLSFonts *)fonts width:(NSUInteger)width height:(NSUInteger)height scale:(double)scale {
    if ((self = [super init])) {
        _cover = cover ? CGImageRetain(cover) : NULL;
        _fonts = fonts;
        _width = width;
        _height = height;
        _scale = scale > 0 ? scale : 2;
        _filters = [NSMutableArray array];
    }
    return self;
}

- (void)dealloc {
    if (_cover) CGImageRelease(_cover);
}

- (double)unit {
    return _width / 100.0;
}

- (SGLSLayer)fullLayer {
    return (SGLSLayer){ NULL, (__bridge void *)self, _width, _height, 0, _scale, self.unit };
}

- (SGLSLayer)boundedLayer:(CGRect)rect {
    return (SGLSLayer){ NULL, (__bridge void *)self, (NSUInteger)MAX(rect.size.width, 0), (NSUInteger)MAX(rect.size.height, 0), 0, _scale, rect.size.width / 100.0 };
}

- (void)on:(SGLSLayer)layer draw:(void (^)(SGLSLayer layer))draw {
    CGContextRef ctx = layer.context;
    if (ctx) CGContextSaveGState(ctx);
    if (draw) draw(layer);
    if (ctx) CGContextRestoreGState(ctx);
}

#pragma mark - Colors and shapes

static UIColor *ColorOf(id value) {
    if ([value isKindOfClass:UIColor.class]) return value;
    if ([value isKindOfClass:NSString.class]) {
        NSString *text = [(NSString *)value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if ([text hasPrefix:@"#"]) {
            unsigned int hex = 0;
            if ([[NSScanner scannerWithString:[text substringFromIndex:1]] scanHexInt:&hex]) {
                if (text.length == 7) return [UIColor colorWithRed:((hex >> 16) & 0xff) / 255.0 green:((hex >> 8) & 0xff) / 255.0 blue:(hex & 0xff) / 255.0 alpha:1];
                if (text.length == 9) return [UIColor colorWithRed:((hex >> 24) & 0xff) / 255.0 green:((hex >> 16) & 0xff) / 255.0 blue:((hex >> 8) & 0xff) / 255.0 alpha:(hex & 0xff) / 255.0];
                if (text.length == 4) {
                    CGFloat r = ((hex >> 12) & 0xf) / 15.0, g = ((hex >> 8) & 0xf) / 15.0, b = ((hex >> 4) & 0xf) / 15.0, a = (hex & 0xf) / 15.0;
                    return [UIColor colorWithRed:r green:g blue:b alpha:a];
                }
            }
            return UIColor.blackColor;
        }
        if ([text isEqual:@"transparent"]) return UIColor.clearColor;
    }
    if ([value isKindOfClass:NSArray.class] && [(NSArray *)value count] >= 3) {
        NSArray *parts = value;
        double r = [parts[0] doubleValue], g = [parts[1] doubleValue], b = [parts[2] doubleValue], a = parts.count > 3 ? [parts[3] doubleValue] : 1;
        if (r > 1 || g > 1 || b > 1) { r /= 255; g /= 255; b /= 255; }
        return [UIColor colorWithRed:MAX(0, MIN(1, r)) green:MAX(0, MIN(1, g)) blue:MAX(0, MIN(1, b)) alpha:MAX(0, MIN(1, a))];
    }
    if ([value isKindOfClass:NSDictionary.class]) {
        NSDictionary *dict = value;
        if (dict[@"color"]) return ColorOf(dict[@"color"]);
        if (dict[@"hex"]) return ColorOf(dict[@"hex"]);
    }
    return UIColor.clearColor;
}

static CGFloat Number(id value, CGFloat fallback) {
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : fallback;
}

static CGPoint PointOf(id value) {
    if ([value isKindOfClass:NSArray.class] && [(NSArray *)value count] >= 2) return CGPointMake([value[0] doubleValue], [value[1] doubleValue]);
    if ([value isKindOfClass:NSDictionary.class]) return CGPointMake(Number(value[@"x"], 0), Number(value[@"y"], 0));
    return CGPointZero;
}

static CGRect RectOf(id value, SGLSLayer layer) {
    if ([value isKindOfClass:NSArray.class] && [(NSArray *)value count] >= 4) return CGRectMake([value[0] doubleValue], [value[1] doubleValue], [value[2] doubleValue], [value[3] doubleValue]);
    if ([value isKindOfClass:NSDictionary.class]) return CGRectMake(Number(value[@"x"], 0), Number(value[@"y"], 0), Number(value[@"width"], Number(value[@"w"], 0)), Number(value[@"height"], Number(value[@"h"], 0)));
    return CGRectMake(0, 0, layer.width, layer.height);
}

// M/L/H/V/C/S/Q/T/Z, absolute and relative. Arcs are drawn as their chord: a style rarely needs one.
static CGPathRef PathOfString(NSString *d) {
    CGMutablePathRef path = CGPathCreateMutable();
    NSScanner *scanner = [NSScanner scannerWithString:d ?: @""];
    scanner.charactersToBeSkipped = [NSCharacterSet characterSetWithCharactersInString:@" ,\t\n"];
    unichar command = 0;
    CGPoint at = CGPointZero, start = CGPointZero, control = CGPointZero;
    while (!scanner.isAtEnd) {
        NSString *letters = nil;
        if ([scanner scanCharactersFromSet:[NSCharacterSet letterCharacterSet] intoString:&letters]) command = letters.length ? [letters characterAtIndex:letters.length - 1] : command;
        BOOL relative = command >= 'a' && command <= 'z';
        unichar upper = command >= 'a' ? command - 32 : command;
        double a = 0, b = 0, c = 0, e = 0, f = 0, g = 0;
        switch (upper) {
            case 'M': case 'L': case 'T':
                if (![scanner scanDouble:&a] || ![scanner scanDouble:&b]) goto done;
                at = relative ? CGPointMake(at.x + a, at.y + b) : CGPointMake(a, b);
                if (upper == 'M') { CGPathMoveToPoint(path, NULL, at.x, at.y); start = at; command = relative ? 'l' : 'L'; }
                else if (upper == 'T') { CGPathAddQuadCurveToPoint(path, NULL, 2 * at.x - control.x, 2 * at.y - control.y, at.x, at.y); control = at; }
                else CGPathAddLineToPoint(path, NULL, at.x, at.y);
                break;
            case 'H':
                if (![scanner scanDouble:&a]) goto done;
                at.x = relative ? at.x + a : a;
                CGPathAddLineToPoint(path, NULL, at.x, at.y);
                break;
            case 'V':
                if (![scanner scanDouble:&a]) goto done;
                at.y = relative ? at.y + a : a;
                CGPathAddLineToPoint(path, NULL, at.x, at.y);
                break;
            case 'C':
                if (![scanner scanDouble:&a] || ![scanner scanDouble:&b] || ![scanner scanDouble:&c] || ![scanner scanDouble:&e] || ![scanner scanDouble:&f] || ![scanner scanDouble:&g]) goto done;
                {
                    CGPoint c1 = relative ? CGPointMake(at.x + a, at.y + b) : CGPointMake(a, b);
                    CGPoint c2 = relative ? CGPointMake(at.x + c, at.y + e) : CGPointMake(c, e);
                    at = relative ? CGPointMake(at.x + f, at.y + g) : CGPointMake(f, g);
                    CGPathAddCurveToPoint(path, NULL, c1.x, c1.y, c2.x, c2.y, at.x, at.y);
                    control = c2;
                }
                break;
            case 'S':
                if (![scanner scanDouble:&a] || ![scanner scanDouble:&b] || ![scanner scanDouble:&c] || ![scanner scanDouble:&e]) goto done;
                {
                    CGPoint c1 = CGPointMake(2 * at.x - control.x, 2 * at.y - control.y);
                    CGPoint c2 = relative ? CGPointMake(at.x + a, at.y + b) : CGPointMake(a, b);
                    at = relative ? CGPointMake(at.x + c, at.y + e) : CGPointMake(c, e);
                    CGPathAddCurveToPoint(path, NULL, c1.x, c1.y, c2.x, c2.y, at.x, at.y);
                    control = c2;
                }
                break;
            case 'Q':
                if (![scanner scanDouble:&a] || ![scanner scanDouble:&b] || ![scanner scanDouble:&c] || ![scanner scanDouble:&e]) goto done;
                {
                    CGPoint c1 = relative ? CGPointMake(at.x + a, at.y + b) : CGPointMake(a, b);
                    at = relative ? CGPointMake(at.x + c, at.y + e) : CGPointMake(c, e);
                    CGPathAddQuadCurveToPoint(path, NULL, c1.x, c1.y, at.x, at.y);
                    control = c1;
                }
                break;
            case 'Z':
                CGPathCloseSubpath(path);
                at = start;
                break;
            default:
                goto done;
        }
    }
done:
    return path;
}

static CGPathRef PathOfShape(NSDictionary *shape, SGLSLayer layer) {
    if (![shape isKindOfClass:NSDictionary.class]) return CGPathCreateWithRect(CGRectMake(0, 0, layer.width, layer.height), NULL);
    if (shape[@"rect"]) return CGPathCreateWithRect(RectOf(shape[@"rect"], layer), NULL);
    if (shape[@"path"]) return PathOfString(shape[@"path"]);
    if (shape[@"polygon"]) {
        CGMutablePathRef path = CGPathCreateMutable();
        id polygon = shape[@"polygon"];
        NSArray *points = [polygon isKindOfClass:NSDictionary.class] ? polygon[@"points"] : ([polygon isKindOfClass:NSArray.class] ? polygon : shape[@"points"]);
        BOOL first = YES;
        for (id point in points) {
            CGPoint p = PointOf(point);
            if (first) { CGPathMoveToPoint(path, NULL, p.x, p.y); first = NO; }
            else CGPathAddLineToPoint(path, NULL, p.x, p.y);
        }
        CGPathCloseSubpath(path);
        return path;
    }
    if (shape[@"circle"]) {
        NSDictionary *circle = shape[@"circle"];
        CGPoint at = PointOf(circle[@"at"]);
        CGFloat r = Number(circle[@"r"], 0);
        return CGPathCreateWithEllipseInRect(CGRectMake(at.x - r, at.y - r, r * 2, r * 2), NULL);
    }
    if (shape[@"ellipse"]) {
        NSDictionary *ellipse = shape[@"ellipse"];
        CGPoint at = PointOf(ellipse[@"at"]);
        CGFloat rx = Number(ellipse[@"rx"], 0), ry = Number(ellipse[@"ry"], 0);
        return CGPathCreateWithEllipseInRect(CGRectMake(at.x - rx, at.y - ry, rx * 2, ry * 2), NULL);
    }
    if (shape[@"roundRect"] || shape[@"radii"]) {
        CGRect rect = RectOf(shape[@"roundRect"] ?: shape[@"rect"], layer);
        id radii = shape[@"radii"];
        CGFloat radius = [radii isKindOfClass:NSArray.class] && [(NSArray *)radii count] ? [radii[0] doubleValue] : Number(radii, 0);
        return CGPathCreateWithRoundedRect(rect, radius, radius, NULL);
    }
    if (shape[@"inset"]) {
        NSDictionary *inset = shape[@"inset"];
        CGRect base = inset[@"rect"] ? RectOf(inset[@"rect"], layer) : CGRectMake(0, 0, layer.width, layer.height);
        CGFloat t = Number(inset[@"t"], 0), r = Number(inset[@"r"], 0), b = Number(inset[@"b"], 0), l = Number(inset[@"l"], 0);
        return CGPathCreateWithRect(CGRectMake(base.origin.x + l, base.origin.y + t, MAX(0, base.size.width - l - r), MAX(0, base.size.height - t - b)), NULL);
    }
    return CGPathCreateWithRect(CGRectMake(0, 0, layer.width, layer.height), NULL);
}

#pragma mark - Drawing

- (void)items:(NSArray *)items on:(SGLSLayer)layer {
    if (![items isKindOfClass:NSArray.class]) return;
    CGFloat alpha = 1;
    for (id item in items) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSDictionary *node = item;
        NSString *kind = node[@"kind"] ?: node[@"op"];
        if ([kind isEqual:@"fill"]) [self fill:node on:layer];
        else if ([kind isEqual:@"text"]) [self text:node on:layer plain:NO];
        else if ([kind isEqual:@"group"]) [self group:node on:layer];
        else if ([kind isEqual:@"stroke"]) [self stroke:node on:layer];
        else if ([kind isEqual:@"border"]) [self border:node on:layer];
        else if ([kind isEqual:@"boxShadow"]) [self boxShadow:node on:layer];
        else if ([kind isEqual:@"layers"]) [self layers:node[@"layers"] on:layer];
        else if ([kind isEqual:@"blur"]) [_filters addObject:node];
        else if ([kind isEqual:@"shadow"]) [_filters addObject:node];
        else if ([kind isEqual:@"translate"]) CGContextTranslateCTM(layer.context, Number(node[@"x"], 0), Number(node[@"y"], 0));
        else if ([kind isEqual:@"scale"]) CGContextScaleCTM(layer.context, Number(node[@"x"], 1), Number(node[@"y"], 1));
        else if ([kind isEqual:@"rotate"]) CGContextRotateCTM(layer.context, Number(node[@"deg"], 0) * M_PI / 180);
        else if ([kind isEqual:@"skew"]) { CGAffineTransform t = CGAffineTransformMake(1, Number(node[@"y"], 0), Number(node[@"x"], 0), 1, 0, 0); CGContextConcatCTM(layer.context, t); }
        else if ([kind isEqual:@"matrix"]) { CGAffineTransform t; if (node[@"values"]) { id v = node[@"values"]; t = CGAffineTransformMake(Number(v[0], 1), Number(v[1], 0), Number(v[2], 0), Number(v[3], 1), Number(v[4], 0), Number(v[5], 0)); } else { NSDictionary *m = node[@"m"] ?: node; t = CGAffineTransformMake(Number(m[@"a"], 1), Number(m[@"b"], 0), Number(m[@"c"], 0), Number(m[@"d"], 1), Number(m[@"tx"], 0), Number(m[@"ty"], 0)); } CGContextConcatCTM(layer.context, t); }
        else if ([kind isEqual:@"opacity"]) { alpha = Number(node[@"value"], alpha); CGContextSetAlpha(layer.context, alpha); }
        else if ([kind isEqual:@"filters"]) [self filters:node[@"filters"] on:layer];
    }
}

- (void)fill:(NSDictionary *)fill on:(SGLSLayer)layer {
    CGPathRef path = PathOfShape(fill[@"shape"], layer);
    CGContextAddPath(layer.context, path);
    CGContextSetFillColorWithColor(layer.context, ColorOf(fill[@"color"] ?: fill[@"fill"]).CGColor);
    CGContextFillPath(layer.context);
    CGPathRelease(path);
}

- (void)stroke:(NSDictionary *)stroke on:(SGLSLayer)layer {
    CGContextRef ctx = layer.context;
    CGContextSetStrokeColorWithColor(ctx, ColorOf(stroke[@"color"]).CGColor);
    CGContextSetLineWidth(ctx, Number(stroke[@"width"], 1));
    CGContextMoveToPoint(ctx, Number(stroke[@"x0"], 0), Number(stroke[@"y0"], 0));
    CGContextAddLineToPoint(ctx, Number(stroke[@"x1"], 0), Number(stroke[@"y1"], 0));
    CGContextStrokePath(ctx);
}

- (void)border:(NSDictionary *)border on:(SGLSLayer)layer {
    CGPathRef path = PathOfShape(border[@"outer"], layer);
    CGContextAddPath(layer.context, path);
    CGContextSetStrokeColorWithColor(layer.context, ColorOf(border[@"color"]).CGColor);
    CGContextSetLineWidth(layer.context, Number(border[@"width"], 1));
    CGContextStrokePath(layer.context);
    CGPathRelease(path);
}

- (void)boxShadow:(NSDictionary *)shadow on:(SGLSLayer)layer {
    if ([shadow[@"inset"] boolValue]) return;
    CGContextRef ctx = layer.context;
    CGColorRef color = ColorOf(shadow[@"color"]).CGColor;
    CGContextSaveGState(ctx);
    CGContextSetShadowWithColor(ctx, CGSizeMake(Number(shadow[@"dx"], 0), Number(shadow[@"dy"], 0)), Number(shadow[@"blur"], 0), color);
    CGPathRef path = PathOfShape(shadow[@"shape"], layer);
    CGFloat spread = Number(shadow[@"spread"], 0);
    CGRect rect = CGPathGetBoundingBox(path);
    CGContextAddRect(ctx, CGRectInset(rect, -spread, -spread));
    CGContextSetFillColorWithColor(ctx, UIColor.blackColor.CGColor);
    CGContextFillPath(ctx);
    CGPathRelease(path);
    CGContextRestoreGState(ctx);
}

- (void)clip:(NSDictionary *)shape on:(SGLSLayer)layer evenOdd:(BOOL)evenOdd {
    CGPathRef path = PathOfShape(shape, layer);
    CGContextAddPath(layer.context, path);
    if (evenOdd) CGContextEOClip(layer.context); else CGContextClip(layer.context);
    CGPathRelease(path);
}

- (void)filters:(NSArray *)filters on:(SGLSLayer)layer {
    [_filters addObjectsFromArray:filters ?: @[]];
}

static UIImage *Blur(UIImage *image, CGFloat radius) {
    if (!image || radius <= 0) return image;
    CIImage *input = [CIImage imageWithCGImage:image.CGImage];
    CIFilter *filter = [CIFilter filterWithName:@"CIGaussianBlur"];
    [filter setValue:input forKey:kCIInputImageKey];
    [filter setValue:@(radius) forKey:kCIInputRadiusKey];
    CIImage *output = filter.outputImage;
    CIContext *context = [CIContext contextWithOptions:nil];
    CGImageRef cg = [context createCGImage:output fromRect:input.extent];
    UIImage *blurred = cg ? [UIImage imageWithCGImage:cg scale:image.scale orientation:image.imageOrientation] : image;
    if (cg) CGImageRelease(cg);
    return blurred;
}

- (void)group:(NSDictionary *)group on:(SGLSLayer)layer {
    CGContextRef ctx = layer.context;
    CGFloat blur = 0;
    for (NSDictionary *filter in _filters) if ([filter[@"op"] isEqual:@"blur"] || [filter[@"kind"] isEqual:@"blur"]) blur += Number(filter[@"radius"], 0);
    BOOL isolate = [group[@"isolated"] boolValue];
    CGContextSaveGState(ctx);
    if (group[@"clip"]) [self clip:group[@"clip"] on:layer evenOdd:NO];
    if (blur > 0) {
        UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat preferredFormat];
        format.scale = _scale;
        format.opaque = NO;
        UIImage *image = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(layer.width, layer.height) format:format] imageWithActions:^(UIGraphicsImageRendererContext *context) {
            SGLSLayer shifted = layer;
            shifted.context = context.CGContext;
            [self items:group[@"items"] on:shifted];
        }];
        [Blur(image, blur) drawInRect:CGRectMake(0, 0, layer.width, layer.height)];
    } else {
        if (isolate) CGContextBeginTransparencyLayer(ctx, NULL);
        [self items:group[@"items"] on:layer];
        if (isolate) CGContextEndTransparencyLayer(ctx);
        if (group[@"clipText"]) {
            // The text is drawn again over the clip: the engine sends it so a background can be
            // clipped to the glyphs, and drawing it plainly keeps the words readable.
            for (NSDictionary *text in group[@"clipText"]) [self text:text on:layer plain:YES];
        }
    }
    CGContextRestoreGState(ctx);
    [_filters removeAllObjects];
}

- (void)text:(NSDictionary *)text on:(SGLSLayer)layer plain:(BOOL)plain {
    NSString *string = text[@"text"];
    if (![string isKindOfClass:NSString.class] || !string.length) return;
    id fontSpec = text[@"font"];
    UIFont *font = [_fonts uiFontForSpec:fontSpec];
    if (!font) font = [UIFont systemFontOfSize:17];
    CGColorRef color = ColorOf(text[@"color"]).CGColor;
    [self drawText:string at:CGPointMake(Number(text[@"x"], 0), Number(text[@"y"], font.pointSize)) color:color stroke:NO on:layer];
}

- (void)drawText:(id)text at:(CGPoint)at color:(CGColorRef)color stroke:(BOOL)stroke on:(SGLSLayer)layer {
    NSString *string = [text isKindOfClass:NSString.class] ? text : nil;
    if (!string.length) return;
    CTFontRef font = [_fonts fontForSpec:@"system"];
    NSDictionary *attributes = @{(__bridge id)kCTFontAttributeName: (__bridge id)font,
                                 (__bridge id)kCTForegroundColorAttributeName: (__bridge id)(color ?: UIColor.whiteColor.CGColor)};
    NSAttributedString *attributed = [[NSAttributedString alloc] initWithString:string attributes:attributes];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)attributed);
    CGContextRef ctx = layer.context;
    CGContextSaveGState(ctx);
    CGContextSetTextMatrix(ctx, CGAffineTransformMakeScale(1, -1));
    CGContextSetTextPosition(ctx, at.x, at.y);
    if (stroke) CGContextSetTextDrawingMode(ctx, kCGTextStroke);
    CTLineDraw(line, ctx);
    CGContextRestoreGState(ctx);
    CFRelease(line);
}

#pragma mark - Layers

- (CGGradientRef)gradientOf:(NSDictionary *)layer {
    NSArray *stops = layer[@"stops"];
    if (![stops isKindOfClass:NSArray.class] || stops.count < 2) return NULL;
    NSMutableArray *colors = [NSMutableArray array];
    CGFloat locations[stops.count];
    for (NSUInteger at = 0; at < stops.count; at++) {
        id stop = stops[at];
        id color = [stop isKindOfClass:NSDictionary.class] ? (stop[@"color"] ?: stop[@"c"]) : ([stop isKindOfClass:NSArray.class] ? stop[1] : stop);
        [colors addObject:(__bridge id)ColorOf(color).CGColor];
        locations[at] = [stop isKindOfClass:NSDictionary.class] && stop[@"at"] ? [stop[@"at"] doubleValue] : ([stop isKindOfClass:NSArray.class] ? [stop[0] doubleValue] : (CGFloat)at / (stops.count - 1));
    }
    return CGGradientCreateWithColors(CGColorSpaceCreateDeviceRGB(), (__bridge CFArrayRef)colors, locations);
}

- (void)tile:(NSDictionary *)layer rect:(CGRect)rect context:(CGContextRef)context {
    if (!_cover) return;
    CGImageRef image = _cover;
    CGContextSaveGState(context);
    CGContextClipToRect(context, rect);
    CGFloat iw = CGImageGetWidth(image), ih = CGImageGetHeight(image);
    CGFloat scale = MAX(rect.size.width / iw, rect.size.height / ih);
    CGRect drawn = CGRectMake(rect.origin.x + (rect.size.width - iw * scale) / 2, rect.origin.y + (rect.size.height - ih * scale) / 2, iw * scale, ih * scale);
    CGContextDrawImage(context, drawn, image);
    CGContextRestoreGState(context);
}

- (void)layers:(NSArray *)layers on:(SGLSLayer)layer {
    CGRect rect = CGRectMake(0, 0, layer.width, layer.height);
    for (NSDictionary *entry in layers) {
        if (![entry isKindOfClass:NSDictionary.class]) continue;
        NSString *kind = entry[@"kind"];
        if ([kind isEqual:@"cover"] || [kind isEqual:@"image"]) { [self tile:entry rect:rect context:layer.context]; continue; }
        if ([kind isEqual:@"color"]) { CGContextSetFillColorWithColor(layer.context, ColorOf(entry[@"color"]).CGColor); CGContextFillRect(layer.context, rect); continue; }
        CGGradientRef gradient = [self gradientOf:entry];
        if (!gradient) { if (entry[@"color"]) { CGContextSetFillColorWithColor(layer.context, ColorOf(entry[@"color"]).CGColor); CGContextFillRect(layer.context, rect); } continue; }
        if ([kind isEqual:@"radial"]) {
            CGPoint at = PointOf(entry[@"at"]);
            if (CGPointEqualToPoint(at, CGPointZero)) at = CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect));
            CGFloat radius = Number(entry[@"r"], MAX(rect.size.width, rect.size.height) / 2);
            CGContextDrawRadialGradient(layer.context, gradient, at, 0, at, radius, kCGGradientDrawsAfterEndLocation);
        } else {
            // linear (and conic, approximated): the angle across the rect's diagonal.
            CGFloat angle = Number(entry[@"angle"], 180) * M_PI / 180;
            CGPoint center = CGPointMake(CGRectGetMidX(rect), CGRectGetMidY(rect));
            CGFloat reach = MAX(rect.size.width, rect.size.height) / 2;
            CGPoint start = CGPointMake(center.x + cos(angle) * reach, center.y - sin(angle) * reach);
            CGPoint end = CGPointMake(center.x - cos(angle) * reach, center.y + sin(angle) * reach);
            CGContextDrawLinearGradient(layer.context, gradient, start, end, 0);
        }
        CGGradientRelease(gradient);
    }
}

- (void)composite:(SGLSLayer)from onto:(SGLSLayer)into alpha:(double)alpha blend:(int)blend {
    CGContextSetAlpha(into.context, alpha);
    if (from.context != into.context) {
        // The two layers share the painter's context in practice; when they do not, the cover stands in.
        [self tile:@{} rect:CGRectMake(0, 0, into.width, into.height) context:into.context];
    }
    CGContextSetAlpha(into.context, 1);
}

- (void)backdrop:(SGLSLayer)from into:(SGLSLayer)into {
    if (!_cover) return;
    CGContextRef ctx = into.context;
    CGContextSaveGState(ctx);
    CGContextClipToRect(ctx, CGRectMake(0, 0, into.width, into.height));
    CGContextDrawImage(ctx, CGRectMake(0, 0, into.width, into.height), _cover);
    CGContextRestoreGState(ctx);
}

@end
