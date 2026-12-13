// The lyrics preview (LyricsPreview.h): the fluid wash and the shader over it, with the track named.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Redesigned/Kit/SGRAccent.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Headers/SPTPlayer.h"
#import "LyricsLook.h"
#import "LyricsPreview.h"
#import "LyricsShader.h"

@implementation SGRLyricsPreviewFluid

+ (Class)layerClass { return CAGradientLayer.class; }

- (CAGradientLayer *)wash { return (CAGradientLayer *)self.layer; }

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.userInteractionEnabled = NO;
    [self updatePace];
    return self;
}

- (void)setHeld:(BOOL)held {
    _held = held;
    [self updatePace];
}

- (void)updatePace {
    CAGradientLayer *wash = self.wash;
    UIColor *accent = SGRAccentColor() ?: UIColor.systemGreenColor;
    wash.colors = @[(id)[accent colorWithAlphaComponent:0.35].CGColor, (id)UIColor.blackColor.CGColor,
                    (id)[accent colorWithAlphaComponent:0.18].CGColor, (id)UIColor.blackColor.CGColor];
    wash.startPoint = CGPointMake(0, 0);
    wash.endPoint = CGPointMake(1, 1);
    [wash removeAnimationForKey:@"pace"];
    if (self.held) return;
    CABasicAnimation *pace = [CABasicAnimation animationWithKeyPath:@"locations"];
    pace.fromValue = @[@0, @0.4, @0.7, @1];
    pace.toValue = @[@0.3, @0.6, @0.9, @1.2];
    pace.duration = MAX(6, self.bounds.size.width / 40);
    pace.autoreverses = YES;
    pace.repeatCount = HUGE_VALF;
    [wash addAnimation:pace forKey:@"pace"];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self updatePace];
}

@end

@implementation SGRLyricsPreview {
    SGRLyricsPreviewFluid *_fluid;
    UILabel *_title, *_artist, *_note;
}

+ (CGFloat)height { return 190; }

- (instancetype)initWithPart:(NSInteger)part {
    if (!(self = [super initWithFrame:CGRectMake(0, 0, 320, [SGRLyricsPreview height])])) return nil;
    _part = part;
    self.clipsToBounds = YES;
    self.backgroundColor = UIColor.blackColor;

    _fluid = [[SGRLyricsPreviewFluid alloc] initWithFrame:self.bounds];
    _fluid.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self addSubview:_fluid];

    _title = [UILabel new];
    _title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    _title.textColor = UIColor.whiteColor;
    _title.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_title];
    _artist = [UILabel new];
    _artist.font = [UIFont systemFontOfSize:12 weight:UIFontWeightRegular];
    _artist.textColor = SGGrey();
    _artist.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_artist];

    _shader = [[SGRLyricsShaderView alloc] initWithFrame:CGRectZero];
    _shader.lines = [SGRLyricsShaderView demoLines];
    _shader.time = 1.2;
    _shader.em = 20;
    [self addSubview:_shader];

    _note = [UILabel new];
    _note.font = SGSubtitleFont();
    _note.textColor = SGGrey();
    _note.textAlignment = NSTextAlignmentCenter;
    [self addSubview:_note];

    [self updateTrack];
    return self;
}

- (void)updateTrack {
    SPTPlayerTrack *track = SGKaraokeTrackFor(SGKaraokePlayingTrack());
    _title.text = track.trackTitle.length ? track.trackTitle : @"Lyrics preview";
    _artist.text = track.artistName ?: @"";
}

- (void)setNote:(NSString *)note {
    _note.text = [note copy];
}

- (NSString *)note { return _note.text; }

- (void)setPart:(NSInteger)part {
    _part = part;
    [self lookChanged];
}

// What the preview says under it: which part it shows and the look's preset.
- (void)lookChanged {
    NSArray<NSString *> *parts = @[@"Lyrics", @"Pronunciation", @"Backing", @"Backing pronunciation", @"Translation"];
    NSString *part = _part >= 0 && _part < (NSInteger)parts.count ? parts[(NSUInteger)_part] : parts.firstObject;
    BOOL own = SGRLyricsLookFlag(@"styleOwn", NO);
    _note.text = [NSString stringWithFormat:@"%@ · %@", part, own ? @"Custom" : @"Default"];
    [_fluid updatePace];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    _title.frame = CGRectMake(16, 12, width - 32, 22);
    _artist.frame = CGRectMake(16, 36, width - 32, 16);
    _note.frame = CGRectMake(16, height - 24, width - 32, 16);
    _shader.frame = CGRectMake(16, 56, width - 32, MAX(20, height - 84));
    [self lookChanged];
}

@end
