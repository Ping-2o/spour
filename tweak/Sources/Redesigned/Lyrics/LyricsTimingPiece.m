// The timing piece (LyricsTimingPiece.h): the lines' timing, a re-ask and an auto switch.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"
#import "LyricsTimingPiece.h"

@implementation SGRLyricsTimingPiece {
    UIImageView *_glyph;
    UILabel *_title, *_detail;
    UIButton *_button;
    UISwitch *_auto;
}

+ (CGFloat)height { return 64; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"clock.arrow.circlepath"]];
    _glyph.tintColor = SGGrey();
    _glyph.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_glyph];

    _title = [UILabel new];
    _title.text = @"Timing";
    _title.font = SGTitleFont();
    _title.textColor = UIColor.whiteColor;
    [self addSubview:_title];

    _detail = [UILabel new];
    _detail.font = SGSubtitleFont();
    _detail.textColor = SGGrey();
    _detail.numberOfLines = 2;
    [self addSubview:_detail];

    _button = [UIButton buttonWithType:UIButtonTypeSystem];
    [_button setTitle:@"Ask again" forState:UIControlStateNormal];
    [_button setTitleColor:SGGreen() forState:UIControlStateNormal];
    _button.titleLabel.font = SGTitleFont();
    [_button addTarget:self action:@selector(askTapped) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_button];

    _auto = [UISwitch new];
    _auto.onTintColor = SGGreen();
    _auto.on = SGFlag(SGRKeyLyricsAutoTiming, NO);
    [_auto addTarget:self action:@selector(autoFlipped) forControlEvents:UIControlEventValueChanged];
    [self addSubview:_auto];
    return self;
}

- (void)setTrackID:(NSString *)trackID {
    _trackID = [trackID copy];
    [self refresh];
}

- (void)refresh {
    NSArray<SGKaraokeLine *> *lines = SGKaraokeLinesForTrack(self.trackID);
    NSString *timing = @"No timing";
    switch (SGKaraokeLinesTiming(lines)) {
        case SGKaraokeTimingWords: timing = @"Word by word"; break;
        case SGKaraokeTimingLine: timing = @"Line by line"; break;
        case SGKaraokeTimingNone: timing = lines.count ? @"No timing" : @"No lyrics yet"; break;
    }
    _detail.text = lines.count ? [NSString stringWithFormat:@"%@, %lu lines", timing, (unsigned long)lines.count] : timing;
    _button.enabled = self.trackID.length > 0;
}

// Spotify's own timing is asked for again; if it is finer than what is kept, it replaces it.
- (void)askTapped {
    if (!self.trackID.length) return;
    SGKaraokeAskSpotifyForTiming(self.trackID);
    _detail.text = @"Asked Spotify. Its timing replaces this when it arrives.";
}

- (void)autoFlipped {
    SGSetEnabled(SGRKeyLyricsAutoTiming, _auto.isOn);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    _glyph.frame = CGRectMake(0, 8, 20, 20);
    _title.frame = CGRectMake(28, 6, width - 28 - 60, 22);
    _auto.frame = CGRectMake(width - CGRectGetWidth(_auto.bounds), 4, CGRectGetWidth(_auto.bounds), CGRectGetHeight(_auto.bounds));
    _detail.frame = CGRectMake(28, 28, width - 28 - 90, 18);
    [_button sizeToFit];
    _button.frame = CGRectMake(width - CGRectGetWidth(_button.bounds), height - 26, CGRectGetWidth(_button.bounds), 24);
}

@end
