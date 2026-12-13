#import "SGSampleCoverView.h"

@implementation SGSampleCoverView {
    NSMutableArray<UIView *> *_standIns;
    NSMutableArray<UIImageView *> *_pictures;
    BOOL _asked;
    CGFloat _radius;
}

- (instancetype)initWithSamples:(NSArray *)samples frame:(CGRect)frame radius:(CGFloat)radius {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _radius = radius;
    _standIns = [NSMutableArray array];
    _pictures = [NSMutableArray array];
    self.clipsToBounds = NO;
    self.userInteractionEnabled = NO;
    self.samples = samples;
    return self;
}

- (void)setSamples:(NSArray *)samples {
    _samples = samples.copy ?: @[];
    for (UIView *view in _standIns) [view removeFromSuperview];
    for (UIView *view in _pictures) [view removeFromSuperview];
    [_standIns removeAllObjects];
    [_pictures removeAllObjects];
    for (NSUInteger i = 0; i < _samples.count; i++) {
        UIView *standIn = [UIView new];
        standIn.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
        standIn.layer.cornerRadius = _radius;
        standIn.clipsToBounds = YES;
        UIImageView *glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"music.note"]];
        glyph.tintColor = [UIColor colorWithWhite:1 alpha:0.35];
        glyph.contentMode = UIViewContentModeCenter;
        glyph.tag = 9;
        [standIn addSubview:glyph];
        [self addSubview:standIn];
        [_standIns addObject:standIn];

        UIImageView *picture = [UIImageView new];
        picture.contentMode = UIViewContentModeScaleAspectFill;
        picture.clipsToBounds = YES;
        picture.layer.cornerRadius = _radius;
        picture.alpha = 0;
        [self addSubview:picture];
        [_pictures addObject:picture];
    }
    _asked = NO;
    [self setNeedsLayout];
}

- (UIImage *)imageFor:(id)sample {
    if ([sample isKindOfClass:UIImage.class]) return sample;
    if ([sample isKindOfClass:NSString.class]) return [UIImage imageNamed:sample];
    return nil;
}

- (void)fillAnimated:(BOOL)animated {
    _asked = YES;
    for (NSUInteger i = 0; i < _samples.count; i++) {
        UIImage *image = [self imageFor:_samples[i]];
        if (!image) continue;
        _pictures[i].image = image;
        void (^show)(void) = ^{ self->_pictures[i].alpha = 1; self->_standIns[i].alpha = 0; };
        if (animated) [UIView animateWithDuration:0.25 animations:show]; else show();
    }
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window && !_asked) [self fillAnimated:YES];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    NSUInteger count = _standIns.count;
    if (!count) return;
    CGFloat slot = CGRectGetWidth(bounds) / count;
    CGFloat side = MIN(slot - 6, CGRectGetHeight(bounds));
    for (NSUInteger i = 0; i < count; i++) {
        CGRect frame = CGRectMake(i * slot + (slot - side) / 2, (CGRectGetHeight(bounds) - side) / 2, side, side);
        _standIns[i].frame = frame;
        _pictures[i].frame = frame;
        UIView *glyph = [_standIns[i] viewWithTag:9];
        glyph.frame = _standIns[i].bounds;
    }
}

@end
