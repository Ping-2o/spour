// See SGLockPlatter.h.
#import "Core/SGCore.h"
#import "SGLockPlatter.h"

@implementation SGLockPlatter {
    UILabel *_title;
    UILabel *_elapsed;
    UILabel *_left;
    UIImageView *_airplay;
    NSArray<UIButton *> *_transport;
    UIView *_track;
    UIView *_fill;
    BOOL _showsArt;
    UIImageView *_art;
    UILabel *_subtitleLabel;
    UIImageView *_star;
    double _progress;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
        self.layer.cornerRadius = 24;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.clipsToBounds = YES;

        _art = [UIImageView new];
        _art.contentMode = UIViewContentModeScaleAspectFill;
        _art.layer.cornerRadius = 8;
        _art.clipsToBounds = YES;
        [self addSubview:_art];

        _title = [UILabel new];
        _title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        _title.textColor = UIColor.whiteColor;
        [self addSubview:_title];

        _subtitleLabel = [UILabel new];
        _subtitleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
        _subtitleLabel.textColor = [UIColor colorWithWhite:1 alpha:0.7];
        [self addSubview:_subtitleLabel];

        _star = [UIImageView new];
        _star.image = [UIImage systemImageNamed:@"star"];
        _star.tintColor = [UIColor colorWithWhite:1 alpha:0.85];
        _star.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_star];

        _airplay = [UIImageView new];
        _airplay.image = [UIImage systemImageNamed:@"airplayaudio"];
        _airplay.tintColor = [UIColor colorWithWhite:1 alpha:0.7];
        _airplay.contentMode = UIViewContentModeScaleAspectFit;
        [self addSubview:_airplay];

        _track = [UIView new];
        _track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.22];
        _track.layer.cornerRadius = 2;
        [self addSubview:_track];
        _fill = [UIView new];
        _fill.backgroundColor = [UIColor colorWithWhite:1 alpha:0.9];
        _fill.layer.cornerRadius = 2;
        [_track addSubview:_fill];

        _elapsed = [UILabel new];
        _elapsed.font = [UIFont monospacedDigitSystemFontOfSize:10 weight:UIFontWeightMedium];
        _elapsed.textColor = [UIColor colorWithWhite:1 alpha:0.6];
        [self addSubview:_elapsed];
        _left = [UILabel new];
        _left.font = _elapsed.font;
        _left.textColor = _elapsed.textColor;
        _left.textAlignment = NSTextAlignmentRight;
        [self addSubview:_left];

        NSMutableArray *buttons = [NSMutableArray array];
        for (NSString *name in @[@"backward.fill", @"play.fill", @"forward.fill"]) {
            UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
            [button setImage:[UIImage systemImageNamed:name] forState:UIControlStateNormal];
            button.tintColor = UIColor.whiteColor;
            button.userInteractionEnabled = NO;
            [self addSubview:button];
            [buttons addObject:button];
        }
        _transport = buttons;
        _showsArt = YES;
    }
    return self;
}

- (UIImageView *)art { return _art; }
- (UIImageView *)star { return _star; }
- (NSString *)subtitle { return _subtitleLabel.text; }
- (void)setSubtitle:(NSString *)subtitle { _subtitleLabel.text = subtitle; }

- (BOOL)showsArt { return _showsArt; }
- (void)setShowsArt:(BOOL)showsArt {
    _showsArt = showsArt;
    _art.hidden = !showsArt;
    [self setNeedsLayout];
}

- (void)setTitle:(NSString *)title elapsed:(NSString *)elapsed left:(NSString *)left progress:(double)progress {
    _title.text = title;
    _elapsed.text = elapsed;
    _left.text = left;
    _progress = MAX(0, MIN(1, progress));
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    CGFloat pad = 14;
    CGFloat artSide = _showsArt ? MIN(44, height - pad * 2) : 0;
    _art.frame = CGRectMake(pad, pad, artSide, artSide);
    _art.hidden = !_showsArt;
    CGFloat textX = pad + (_showsArt ? artSide + 10 : 0);
    CGFloat textWidth = width - textX - pad - 22;
    _title.frame = CGRectMake(textX, pad - 1, textWidth, 18);
    _subtitleLabel.frame = CGRectMake(textX, CGRectGetMaxY(_title.frame), textWidth, 16);
    _star.frame = CGRectMake(width - pad - 16, pad, 16, 16);

    CGFloat controlsY = height - pad - 20;
    _track.frame = CGRectMake(pad, controlsY - 16, width - pad * 2, 4);
    _fill.frame = CGRectMake(0, 0, _track.bounds.size.width * _progress, 4);
    _elapsed.frame = CGRectMake(pad, CGRectGetMaxY(_track.frame) + 12, 70, 12);
    _left.frame = CGRectMake(width - pad - 70, CGRectGetMaxY(_track.frame) + 12, 70, 12);

    CGFloat buttonWidth = 40;
    CGFloat startX = (width - buttonWidth * _transport.count) / 2;
    for (NSUInteger at = 0; at < _transport.count; at++) {
        _transport[at].frame = CGRectMake(startX + at * buttonWidth, controlsY, buttonWidth, 24);
    }
    _airplay.frame = CGRectMake(width - pad - 16, controlsY + 2, 18, 18);
}

@end
