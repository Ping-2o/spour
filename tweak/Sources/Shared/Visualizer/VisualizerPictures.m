#import "VisualizerPictures.h"
#import "ShaderImages.h"
#import "Core/SGCore.h"

@implementation SGVisualizerPicture
- (void)dealloc { _texture = nil; _second = nil; }
@end

// A name drawn into a texture, transparent around the letters: the logo the shader samples.
static id<MTLTexture> SGVisualizerNameTexture(id<MTLDevice> device, NSString *name, UIFont *font, UIColor *color, CGSize size) {
    if (!device || !name.length || size.width < 1 || size.height < 1) return nil;
    UIGraphicsBeginImageContextWithOptions(size, NO, 1);
    [name drawInRect:CGRectMake(0, (size.height - font.lineHeight) / 2, size.width, font.lineHeight)
      withAttributes:@{NSFontAttributeName: font, NSForegroundColorAttributeName: color ?: UIColor.whiteColor}];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image ? SGShaderTextureFromImage(device, image, NO) : nil;
}

@implementation SGVisualizerPictures {
    id<MTLDevice> _device;
    SGVisualizerPicture *_disc, *_logo, *_photo;
    NSString *_coverAlbum, *_album, *_demoArtist, *_trackKey;
    UIImage *_cover, *_discCover;
    NSTimeInterval _albumSince;
    BOOL _stepped, _drawing, _still, _demo;
    NSUInteger _uses;
}

- (instancetype)initWithDevice:(id<MTLDevice>)device {
    if (!(self = [super init])) return nil;
    _device = device;
    _disc = [SGVisualizerPicture new];
    _logo = [SGVisualizerPicture new];
    _photo = [SGVisualizerPicture new];
    _disc.key = @"disc";
    _logo.key = @"logo";
    _photo.key = @"photo";
    return self;
}

- (NSUInteger)uses { return _uses; }
- (BOOL)drawing { return _drawing; }
- (BOOL)still { return _still; }
- (void)setStill:(BOOL)still { _still = still; }
- (BOOL)demo { return _demo; }
- (void)setDemo:(BOOL)demo { _demo = demo; }
- (NSString *)demoArtist { return _demoArtist; }
- (void)setDemoArtist:(NSString *)artist { _demoArtist = [artist copy]; }
- (UIImage *)cover { return _cover; }

- (SGVisualizerPicture *)disc { return _disc; }
- (SGVisualizerPicture *)logo { return _logo; }
- (SGVisualizerPicture *)photo { return _photo; }
- (NSString *)track { return _trackKey; }
- (NSString *)album { return _album; }

// The disc's colour: the cover shrunk to one pixel, so the shell around the disc reads as the art's.
- (UIColor *)discMaterial {
    if (!_discCover) return nil;
    CGSize one = CGSizeMake(1, 1);
    UIGraphicsBeginImageContextWithOptions(one, NO, 1);
    [_discCover drawInRect:CGRectMake(0, 0, 1, 1)];
    UIImage *pixel = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    CGImageRef image = pixel.CGImage;
    if (!image) return nil;
    unsigned char bytes[4] = {0, 0, 0, 255};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(bytes, 1, 1, 8, 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGColorSpaceRelease(space);
    if (!context) return nil;
    CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), image);
    CGContextRelease(context);
    return [UIColor colorWithRed:bytes[0] / 255.0 green:bytes[1] / 255.0 blue:bytes[2] / 255.0 alpha:1];
}

- (void)setCover:(UIImage *)cover {
    _cover = cover;
    [self updateDisc];
    [self updateLogoOf:_trackKey name:_logo.asked ?: @""];
}

- (void)setUses:(NSUInteger)uses { _uses = uses; }
- (void)setDrawing:(BOOL)drawing { _drawing = drawing; }
- (void)dropPhotoTicket { _photo.asked = nil; _photo.ready = 0; }

- (BOOL)eases { return !_still; }

- (void)update {
    [self updateDisc];
}

- (void)took:(id<MTLTexture>)texture second:(id<MTLTexture>)second key:(NSString *)key from:(NSString *)from real:(BOOL)real aspect:(float)aspect {
    SGVisualizerPicture *picture = [key isEqualToString:@"logo"] ? _logo : [key isEqualToString:@"photo"] ? _photo : _disc;
    if (!texture) return;
    picture.second = picture.texture;
    picture.texture = texture;
    picture.key = key;
    picture.from = from;
    picture.real = real ? 1 : 0;
    picture.aspect = aspect > 0 ? aspect : (texture.height ? (float)texture.width / texture.height : 1);
    picture.current = YES;
    picture.ready = _still ? 1 : 0;
}

- (void)updateDisc {
    if (!_cover || (_discCover == _cover && _disc.texture)) { _discCover = _cover; return; }
    _discCover = _cover;
    id<MTLTexture> texture = SGShaderTextureFromImage(_device, _cover, NO);
    [self took:texture second:nil key:@"disc" from:@"cover" real:!texture ? NO : YES
         aspect:_cover.size.height > 0 ? (float)(_cover.size.width / _cover.size.height) : 1];
    _albumSince = NSDate.date.timeIntervalSince1970;
}

- (void)updateLogoOf:(NSString *)track name:(NSString *)name {
    if (!name.length) return;
    if ([_logo.asked isEqualToString:name] && _logo.texture) return;
    [self drawName:name of:_logo ask:YES];
}

- (void)drawName:(NSString *)name of:(SGVisualizerPicture *)picture ask:(BOOL)ask {
    if (!name.length) return;
    picture.asked = name;
    picture.asks++;
    UIFont *font = [UIFont systemFontOfSize:64 weight:UIFontWeightHeavy];
    CGFloat width = MIN(1024, [name sizeWithAttributes:@{NSFontAttributeName: font}].width + 32);
    id<MTLTexture> texture = SGVisualizerNameTexture(_device, name, font, UIColor.whiteColor, CGSizeMake(MAX(width, 1), 96));
    [self took:texture second:nil key:@"logo" from:@"name" real:YES aspect:width / 96.0];
}

- (void)updatePhotoOf:(NSString *)key track:(NSString *)track {
    // The photo is the store's artist image; the mod has only the cover, so it stands in for it and
    // is marked not real, which is what the shader's `photoReady` reports.
    if (!key.length) return;
    _trackKey = [track copy];
    if ([_photo.asked isEqualToString:key] && _photo.texture) return;
    _photo.asked = key;
    _photo.asks++;
    id<MTLTexture> texture = _cover ? SGShaderTextureFromImage(_device, _cover, NO) : nil;
    [self took:texture second:nil key:@"photo" from:@"cover" real:NO
         aspect:_cover.size.height > 0 ? (float)(_cover.size.width / _cover.size.height) : 1];
}

- (void)step:(const SGVisualizerFrame *)frame dt:(double)dt {
    BOOL any = NO;
    for (SGVisualizerPicture *picture in @[_disc, _logo, _photo]) {
        float target = picture.texture ? 1 : 0;
        float ease = _still ? 1 : (float)(dt * 3);
        if (picture.ready < target) picture.ready = MIN(1, picture.ready + ease);
        else if (picture.ready > target) picture.ready = MAX(0, picture.ready - ease);
        if (picture.texture) any = YES;
    }
    _stepped = YES;
    _uses = any ? _uses : 0;
}

- (BOOL)shown { return _disc.texture || _logo.texture || _photo.texture; }
@end
