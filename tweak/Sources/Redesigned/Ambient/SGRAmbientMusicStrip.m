#import "Redesigned/Ambient/SGRAmbientMusicStrip.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/Ambient/SGAmbient.h"

@implementation SGRAmbientMusicStrip {
    UIView *_glass;
    UIImageView *_cover;
    UILabel *_title;
    UILabel *_artist;
    UIButton *_play;
    UIButton *_next;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.clearColor;
    _cover = [UIImageView new];
    _cover.contentMode = UIViewContentModeScaleAspectFill;
    _cover.clipsToBounds = YES;
    _cover.layer.cornerRadius = 6;
    _cover.layer.cornerCurve = kCACornerCurveContinuous;
    _cover.userInteractionEnabled = YES;
    [_cover addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(openMusic)]];
    [self addSubview:_cover];
    _title = [UILabel new];
    _title.font = SGRFont(UIFontTextStyleSubheadline, UIFontWeightSemibold, UIContentSizeCategoryExtraLarge);
    _title.textColor = SGRPrimary();
    _title.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_title];
    _artist = [UILabel new];
    _artist.font = SGRFont(UIFontTextStyleCaption1, UIFontWeightRegular, UIContentSizeCategoryLarge);
    _artist.textColor = SGRSecondary();
    _artist.lineBreakMode = NSLineBreakByTruncatingTail;
    [self addSubview:_artist];
    _play = [self button:@"play.fill" action:@selector(togglePlay) label:@"Play"];
    _next = [self button:@"forward.fill" action:@selector(skip) label:@"Next"];
    [self addSubview:_play];
    [self addSubview:_next];
    SGAddPlayerStateObserver(self);
    [self playerStateDidChange:SGPlayerState()];
    return self;
}

- (UIButton *)button:(NSString *)symbol action:(SEL)action label:(NSString *)label {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    button.tintColor = SGRPrimary();
    button.accessibilityLabel = label;
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    _title.text = state.track.trackTitle ?: @"Nothing playing";
    _artist.text = state.track.artistName ?: @"";
    [_play setImage:[UIImage systemImageNamed:state.isPlaying ? @"pause.fill" : @"play.fill"] forState:UIControlStateNormal];
    self.hidden = !state.track;
    [self artworkChanged];
}

- (void)artworkChanged {
    UIImage *image = SGRNowPlayingArtwork(NULL, NULL);
    _cover.image = image;
    _cover.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.12];
    [self setNeedsLayout];
}

- (void)togglePlay {
    SPTPlayerState *state = SGPlayerState();
    if (state.isPlaying) [SGPlayer() pause:nil];
    else [SGPlayer() resume:nil];
}

- (void)openMusic {
    if (self.onOpen) self.onOpen();
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture { return YES; }

- (void)skip {
    [SGPlayer() skipToNextTrackWithOptions:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    _glass = SGRGlassCapsuleInside(self, "SGRAmbientMusicStrip", CGSizeMake(width, height), NO);
    _cover.frame = CGRectMake(8, (height - 40) / 2, 40, 40);
    _next.frame = CGRectMake(width - 44, (height - 32) / 2, 32, 32);
    _play.frame = CGRectMake(width - 80, (height - 32) / 2, 32, 32);
    CGFloat textX = 58, textWidth = MAX(1, width - textX - 88);
    _title.frame = CGRectMake(textX, height / 2 - 18, textWidth, 20);
    _artist.frame = CGRectMake(textX, height / 2 + 2, textWidth, 16);
}

@end
