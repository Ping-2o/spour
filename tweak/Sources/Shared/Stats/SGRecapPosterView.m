#import "SGRecapPosterView.h"
#import "SGRecap.h"
#import "SGRecapPeriod.h"
#import "SGStatsItem.h"
#import "Stats.h"

@implementation SGRecapPosterView

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = UIColor.blackColor;
        self.contentMode = UIViewContentModeRedraw;
    }
    return self;
}

- (void)setRecap:(SGRecap *)recap {
    _recap = recap;
    [self setNeedsDisplay];
}

- (void)drawIn:(CGRect)rect {
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    NSArray *colors = @[ (id)[UIColor colorWithRed:0.16 green:0.10 blue:0.24 alpha:1].CGColor,
                        (id)[UIColor colorWithRed:0.04 green:0.05 blue:0.09 alpha:1].CGColor ];
    CGGradientRef gradient = CGGradientCreateWithColors(space, (__bridge CFArrayRef)colors, NULL);
    CGContextDrawLinearGradient(context, gradient, CGPointMake(0, 0), CGPointMake(0, CGRectGetHeight(rect)), 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);

    CGFloat width = CGRectGetWidth(rect);
    CGFloat margin = width * 0.08;
    __block CGFloat y = margin;
    void (^draw)(NSString *, UIFont *, UIColor *, CGFloat) = ^(NSString *text, UIFont *font, UIColor *color, CGFloat height) {
        [text drawInRect:CGRectMake(margin, y, width - margin * 2, height) withAttributes:@{ NSFontAttributeName: font, NSForegroundColorAttributeName: color }];
        y += height;
    };

    draw(@"SPOUR", [UIFont systemFontOfSize:width * 0.045 weight:UIFontWeightHeavy], [UIColor colorWithWhite:1 alpha:0.55], width * 0.06);
    draw(@"RECAP", [UIFont systemFontOfSize:width * 0.12 weight:UIFontWeightBlack], UIColor.whiteColor, width * 0.14);
    draw(self.recap.period.name ?: @"Your listening", [UIFont systemFontOfSize:width * 0.055 weight:UIFontWeightSemibold], [UIColor colorWithWhite:1 alpha:0.75], width * 0.08);
    y += width * 0.06;
    draw(SGStatsDurationText(self.recap.ms, NO), [UIFont systemFontOfSize:width * 0.16 weight:UIFontWeightBlack], UIColor.whiteColor, width * 0.18);
    draw([NSString stringWithFormat:@"%lld plays · %lld songs · %lld artists", self.recap.plays, self.recap.trackCount, self.recap.artistCount],
         [UIFont systemFontOfSize:width * 0.04 weight:UIFontWeightMedium], [UIColor colorWithWhite:1 alpha:0.65], width * 0.07);
    y += width * 0.06;

    NSArray<NSString *> *heads = @[ @"TOP SONG", @"TOP ARTIST", @"TOP ALBUM" ];
    NSArray<SGStatsItem *> *items = @[ self.recap.tracks.firstObject ?: [SGStatsItem new],
                                      self.recap.artists.firstObject ?: [SGStatsItem new],
                                      self.recap.albums.firstObject ?: [SGStatsItem new] ];
    for (NSInteger i = 0; i < 3; i++) {
        draw(heads[(NSUInteger)i], [UIFont systemFontOfSize:width * 0.032 weight:UIFontWeightBold], [UIColor colorWithWhite:1 alpha:0.45], width * 0.05);
        NSString *line = items[(NSUInteger)i].title ?: @"";
        if (i > 0 && items[(NSUInteger)i].subtitle.length) line = [line stringByAppendingFormat:@" · %@", items[(NSUInteger)i].subtitle];
        draw(line, [UIFont systemFontOfSize:width * 0.058 weight:UIFontWeightBold], UIColor.whiteColor, width * 0.08);
        y += width * 0.02;
    }

    NSString *footer = @"spour";
    [footer drawInRect:CGRectMake(margin, CGRectGetHeight(rect) - margin - width * 0.05, width - margin * 2, width * 0.05)
        withAttributes:@{ NSFontAttributeName: [UIFont systemFontOfSize:width * 0.035 weight:UIFontWeightSemibold],
                          NSForegroundColorAttributeName: [UIColor colorWithWhite:1 alpha:0.4] }];
}

- (void)drawRect:(CGRect)rect {
    [self drawIn:rect];
}

- (UIImage *)image {
    CGSize size = CGSizeMake(1080, 1920);
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:size];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [self drawIn:CGRectMake(0, 0, size.width, size.height)];
    }];
}

@end
