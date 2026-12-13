// Web player: the link's QR code (SGWebPlayerCodeView.h).
#import "SGWebPlayerCodeView.h"
#import "Core/SGCore.h"
#import "Shared/WebPlayer/WebPlayer.h"
#import <CoreImage/CoreImage.h>

@implementation SGWebPlayerCodeView {
    UIImageView *_code;
    NSString *_shown;
    CGFloat _side;
    CGFloat _radius;
}

- (instancetype)initWithSide:(CGFloat)side radius:(CGFloat)radius {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, side, side)])) return nil;
    _side = side;
    _radius = radius;
    self.backgroundColor = UIColor.clearColor;
    self.userInteractionEnabled = NO;
    _code = [[UIImageView alloc] initWithFrame:self.bounds];
    _code.contentMode = UIViewContentModeScaleAspectFit;
    // The code is dark on light whatever the look: a scanner needs the contrast.
    _code.backgroundColor = UIColor.whiteColor;
    _code.layer.cornerRadius = radius;
    _code.layer.cornerCurve = kCACornerCurveContinuous;
    _code.clipsToBounds = YES;
    [self addSubview:_code];
    [self showLink];
    return self;
}

- (void)dealloc {
    _code.image = nil;
}

- (CGRect)codeFrame {
    CGFloat side = MIN(_side, MIN(self.bounds.size.width, self.bounds.size.height));
    return CGRectMake((self.bounds.size.width - side) / 2, (self.bounds.size.height - side) / 2, side, side);
}

// The QR generator draws one pixel per module; it is scaled up with nearest-neighbour so the modules
// stay square and sharp.
static UIImage *SGQRCode(NSString *text, CGFloat side) {
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    CIFilter *filter = [CIFilter filterWithName:@"CIQRCodeGenerator"];
    if (!data.length || !filter) return nil;
    [filter setValue:data forKey:@"inputMessage"];
    [filter setValue:@"M" forKey:@"inputCorrectionLevel"];
    CIImage *image = filter.outputImage;
    if (!image) return nil;
    CGRect extent = image.extent;
    if (extent.size.width < 1 || extent.size.height < 1) return nil;
    CGFloat scale = side / extent.size.width;
    image = [image imageByApplyingTransform:CGAffineTransformMakeScale(scale, scale)];
    static CIContext *context;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ context = [CIContext contextWithOptions:nil]; });
    CGImageRef cgImage = [context createCGImage:image fromRect:image.extent];
    if (!cgImage) return nil;
    UIImage *code = [UIImage imageWithCGImage:cgImage scale:UIScreen.mainScreen.scale orientation:UIImageOrientationUp];
    CGImageRelease(cgImage);
    return code;
}

- (void)showLink {
    NSString *link = SGWebPlayerLink();
    if ([link isEqualToString:_shown] && _code.image) return;
    _shown = [link copy];
    CGFloat side = MAX(1, [self codeFrame].size.width) * UIScreen.mainScreen.scale;
    _code.image = SGQRCode(link, side);
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _code.frame = [self codeFrame];
    _code.layer.cornerRadius = _radius;
}

@end
