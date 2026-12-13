#import <AVFoundation/AVFoundation.h>
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Redesigned/Lyrics/SGRKaraokeView.h"
#import "PlayerStage.h"

#pragma mark - one song's cover

@implementation SGRPlayerChangeCard {
    CALayer *_face, *_pictureLayer, *_dim;
    AVPlayerLayer *_video;
    AVPlayer *_shared;
    CGFloat _videoShown;
    BOOL _hasPicture;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.userInteractionEnabled = NO;
    self.clipsToBounds = YES;
    _face = [CALayer layer];
    _face.backgroundColor = UIColor.blackColor.CGColor;
    [self.layer addSublayer:_face];
    _pictureLayer = [CALayer layer];
    _pictureLayer.contentsGravity = kCAGravityResizeAspectFill;
    _pictureLayer.masksToBounds = YES;
    [self.layer addSublayer:_pictureLayer];
    _dim = [CALayer layer];
    _dim.backgroundColor = [UIColor.blackColor colorWithAlphaComponent:0.18].CGColor;
    _dim.opacity = 0;
    [self.layer addSublayer:_dim];
    return self;
}

- (void)setPicture:(UIImage *)picture {
    _hasPicture = picture != nil;
    _pictureLayer.contents = (__bridge id)picture.CGImage;
}

- (BOOL)hasPicture {
    return _hasPicture;
}

- (void)sharePlayer:(AVPlayer *)player {
    _shared = player;
    if (!_video) {
        _video = [AVPlayerLayer layer];
        _video.videoGravity = AVLayerVideoGravityResizeAspectFill;
        _video.opacity = 0;
        [self.layer addSublayer:_video];
    }
    _video.player = player;
}

- (BOOL)tickVideo {
    if (!_video || !_video.player) return NO;
    BOOL playing = _video.player.rate > 0 || _video.player.currentItem.status == AVPlayerItemStatusReadyToPlay;
    float shown = playing ? 1 : 0;
    if (shown == _videoShown) return !playing && _video.player.currentItem.status == AVPlayerItemStatusUnknown;
    _videoShown = shown;
    [CATransaction begin];
    [CATransaction setAnimationDuration:0.25];
    _video.opacity = shown;
    [CATransaction commit];
    return NO;
}

- (void)showVideoAtOnce {
    _videoShown = 1;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _video.opacity = 1;
    [CATransaction commit];
}

- (void)layAt:(CGRect)frame scale:(CGFloat)scale {
    self.frame = frame;
    CGFloat side = MIN(CGRectGetWidth(frame), CGRectGetHeight(frame)) * MAX(0.2, scale);
    CGRect face = CGRectMake((CGRectGetWidth(frame) - side) / 2, (CGRectGetHeight(frame) - side) / 2, side, side);
    CGFloat radius = side * 0.06;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _face.frame = face;
    _face.cornerRadius = radius;
    _pictureLayer.frame = face;
    _pictureLayer.cornerRadius = radius;
    _dim.frame = face;
    _dim.cornerRadius = radius;
    _video.frame = face;
    _video.cornerRadius = radius;
    [CATransaction commit];
}

- (void)stop {
    [_video.player pause];
    _video.player = nil;
    _shared = nil;
}

- (void)setPaused:(BOOL)paused {
    if (!_video.player) return;
    if (paused) [_video.player pause];
    else [_video.player play];
}

- (void)dealloc {
    [self stop];
}

@end

#pragma mark - the stage

@implementation SGRPlayerChangeStage

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.clipsToBounds = YES;
    _gone = [NSMutableArray array];
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (!self.window) {
        for (SGRPlayerChangeCard *card in _gone) [card stop];
        [_gone removeAllObjects];
    }
}

- (void)setLeaving:(SGRPlayerChangeCard *)leaving {
    [_leaving removeFromSuperview];
    _leaving = leaving;
    if (leaving) [self insertSubview:leaving atIndex:0];
}

- (void)setComing:(SGRPlayerChangeCard *)coming {
    [_coming removeFromSuperview];
    _coming = coming;
    if (coming) [self addSubview:coming];
}

- (void)showFraction:(CGFloat)fraction direction:(CGFloat)direction {
    fraction = MAX(0, MIN(1, fraction));
    CGRect bounds = self.bounds;
    CGFloat width = CGRectGetWidth(bounds);
    if (_coming) {
        _coming.frame = CGRectOffset(bounds, direction * (1 - fraction) * width, 0);
        _coming.alpha = 0.55 + 0.45 * fraction;
    }
    if (_leaving) {
        _leaving.frame = CGRectOffset(bounds, -direction * fraction * width * 0.35, 0);
        _leaving.alpha = 1 - 0.45 * fraction;
    }
}

- (void)settleFraction:(CGFloat)fraction {
    BOOL finish = fraction >= 0.5;
    CGRect bounds = self.bounds;
    SGRPlayerChangeCard *leaving = _leaving, *coming = _coming;
    [UIView animateWithDuration:0.28 delay:0 options:UIViewAnimationOptionCurveEaseOut animations:^{
        if (coming) {
            coming.frame = bounds;
            coming.alpha = 1;
        }
        if (leaving) {
            leaving.frame = CGRectOffset(bounds, finish ? -CGRectGetWidth(bounds) * 0.35 : 0, 0);
            leaving.alpha = finish ? 0 : 1;
        }
    } completion:^(BOOL done) {
        if (!finish) return;
        if (leaving) {
            [leaving removeFromSuperview];
            [self.gone addObject:leaving];
            while (self.gone.count > 2) {
                SGRPlayerChangeCard *oldest = self.gone.firstObject;
                [oldest stop];
                [self.gone removeObjectAtIndex:0];
            }
        }
        if (self.leaving == leaving) self.leaving = nil;
        if (self.coming == coming) self.coming = nil;
    }];
}

- (void)setPaused:(BOOL)paused {
    [_coming setPaused:paused];
    [_leaving setPaused:paused];
    for (SGRPlayerChangeCard *card in _gone) [card setPaused:paused];
}

@end

#pragma mark - the swipe and the ticker

@implementation SGRPlayerChangeSwipe

- (void)panned:(UIPanGestureRecognizer *)pan {
    SGRPlayerChangeStage *stage = self.stage;
    if (!stage || !stage.coming) return;
    CGFloat width = MAX(1, CGRectGetWidth(stage.bounds));
    CGPoint move = [pan translationInView:stage];
    CGFloat fraction = MIN(1, fabs(move.x) / width);
    CGFloat direction = move.x < 0 ? 1 : -1;
    switch (pan.state) {
        case UIGestureRecognizerStateChanged:
            [stage showFraction:fraction direction:direction];
            break;
        case UIGestureRecognizerStateEnded:
        case UIGestureRecognizerStateCancelled: {
            CGFloat speed = [pan velocityInView:stage].x;
            BOOL finish = fraction > 0.35 || (direction * speed) > 500;
            [stage settleFraction:finish ? 1 : 0];
            break;
        }
        default:
            break;
    }
}

@end

@implementation SGRPlayerChangeTicker {
    CADisplayLink *_link;
}

- (void)setStage:(SGRPlayerChangeStage *)stage {
    _stage = stage;
    [_link invalidate];
    _link = nil;
    if (!stage) return;
    _link = [CADisplayLink displayLinkWithTarget:self selector:@selector(tick:)];
    _link.preferredFrameRateRange = CAFrameRateRangeMake(30, 120, 60);
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)tick:(CADisplayLink *)link {
    SGRPlayerChangeStage *stage = self.stage;
    if (!stage || !stage.window) {
        [link invalidate];
        _link = nil;
        return;
    }
    [stage.coming tickVideo];
    [stage.leaving tickVideo];
}

- (void)dealloc {
    [_link invalidate];
}

@end

#pragma mark - the overlay

@implementation SGRPlayerStageThumb

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _face = [UIView new];
    _face.userInteractionEnabled = NO;
    _face.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.18];
    _face.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_face];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    self.isAccessibilityElement = YES;
    self.accessibilityLabel = @"Show the player";
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _face.frame = self.bounds;
    _face.layer.cornerRadius = CGRectGetWidth(self.bounds) / 2;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event {
    return CGRectContainsPoint(CGRectInset(self.bounds, -10, -10), point);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    _face.alpha = highlighted ? 0.55 : 1;
}

- (void)tapped {
    if (self.onTap) self.onTap();
}

- (BOOL)accessibilityActivate {
    [self sendActionsForControlEvents:UIControlEventTouchUpInside];
    return YES;
}

@end

@implementation SGRPlayerStageOverlay

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _cover = [[UIImageView alloc] initWithFrame:CGRectZero];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.userInteractionEnabled = NO;
    [self addSubview:_cover];
    _thumb = [[SGRPlayerStageThumb alloc] initWithFrame:CGRectZero];
    [self addSubview:_thumb];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _cover.frame = self.bounds;
    _thumb.frame = CGRectMake(CGRectGetWidth(self.bounds) - 56, CGRectGetHeight(self.bounds) - 56, 44, 44);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    if (!self.userInteractionEnabled || self.hidden || self.alpha < 0.01) return nil;
    CGPoint thumb = [self convertPoint:point toView:_thumb];
    if ([_thumb pointInside:thumb withEvent:event]) return _thumb;
    UIView *stage = self.stage;
    if (stage) {
        CGPoint inStage = [self convertPoint:point toView:stage];
        UIView *hit = [stage hitTest:inStage withEvent:event];
        if (hit) return hit;
    }
    return nil;
}

@end

#pragma mark - the wide stage

@implementation SGRPlayerWideStage

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    _box = [SGRPlayerLyricsPassThrough new];
    [self addSubview:_box];
    _lyrics = [[SGRKaraokeView alloc] initWithFrame:CGRectZero];
    [_box addSubview:_lyrics];
    _empty = [UILabel new];
    _empty.font = SGRFont(UIFontTextStyleBody, UIFontWeightMedium, UIContentSizeCategoryAccessibilityLarge);
    _empty.textColor = SGRSecondary();
    _empty.textAlignment = NSTextAlignmentCenter;
    _empty.text = @"No lyrics for this song";
    _empty.hidden = YES;
    [_box addSubview:_empty];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _box.frame = self.bounds;
    _lyrics.frame = _box.bounds;
    _empty.frame = CGRectInset(_box.bounds, SGRSideMargin, 0);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    if (hit == self) return nil;
    return hit;
}

@end

#pragma mark - the card face and pass-through

@implementation SGRPlayerCardFace {
    CAGradientLayer *_light;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;
    self.backgroundColor = UIColor.clearColor;
    self.clipsToBounds = YES;
    _light = [CAGradientLayer layer];
    _light.colors = @[(id)[UIColor.whiteColor colorWithAlphaComponent:0.18].CGColor,
                      (id)[UIColor.whiteColor colorWithAlphaComponent:0.06].CGColor];
    _light.startPoint = CGPointMake(0.5, 0);
    _light.endPoint = CGPointMake(0.5, 1);
    [self.layer addSublayer:_light];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _light.frame = self.bounds;
    self.layer.cornerRadius = 16;
    self.layer.cornerCurve = kCACornerCurveContinuous;
}

@end

@implementation SGRPlayerPassThrough
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    return nil;
}
@end

@implementation SGRPlayerLyricsPassThrough
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return hit == self ? nil : hit;
}
@end
