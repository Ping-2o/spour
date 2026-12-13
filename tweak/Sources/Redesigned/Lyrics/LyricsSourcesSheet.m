// The source and timing sheet (LyricsSourcesSheet.h): a card of what the lines shown for the track
// are, and a dial for the offset that shifts them.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Headers/SPTPlayer.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LyricsSources/LyricsSources.h"
#import "LyricsLook.h"
#import "LyricsSourcesSheet.h"
#import "LyricsTimingPiece.h"

@interface SGRLyricsSourcesSheet ()
@property (nonatomic, copy, readwrite) NSString *trackID;
@end

@implementation SGRLyricsSourcesSheet {
    UIScrollView *_scroll;
    UIStackView *_content;
    UILabel *_subtitleLabel, *_sourceValue, *_timingValue, *_linesValue, *_offsetValue;
    UISlider *_dial;
    UIButton *_reset;
}

- (instancetype)initWithTrack:(NSString *)trackID {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _trackID = [trackID copy];
    self.title = @"Lyrics source";
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

// "Title - Artist" for a track the player has reported, its id otherwise.
- (NSString *)subtitleFor:(NSString *)trackID {
    SPTPlayerTrack *track = SGKaraokeTrackFor(trackID);
    if (!track) return trackID ?: @"";
    NSString *title = track.trackTitle ?: @"", *artist = track.artistName ?: @"";
    if (!title.length) return artist.length ? artist : (trackID ?: @"");
    return artist.length ? [NSString stringWithFormat:@"%@ - %@", title, artist] : title;
}

// Whether the sheet's track is the one playing now.
- (BOOL)local {
    return [SGKaraokePlayingTrack() isEqualToString:self.trackID];
}

#pragma mark - building

static UILabel *label(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    return label;
}

// One line of the card: its name on the left, grey, and the value it stands for on the right.
- (UIView *)rowNamed:(NSString *)name readout:(UILabel *)readout {
    UILabel *title = label(name, SGTitleFont(), SGGrey());
    readout.font = SGTitleFont();
    readout.textColor = UIColor.whiteColor;
    readout.textAlignment = NSTextAlignmentRight;
    [readout setContentHuggingPriority:UILayoutPriorityDefaultHigh forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[title, readout]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentFirstBaseline;
    row.spacing = 12;
    return row;
}

- (UIView *)card {
    _sourceValue = label(@"", SGTitleFont(), UIColor.whiteColor);
    _timingValue = label(@"", SGTitleFont(), UIColor.whiteColor);
    _linesValue = label(@"", SGTitleFont(), UIColor.whiteColor);
    UIStackView *rows = [[UIStackView alloc] initWithArrangedSubviews:@[
        [self rowNamed:@"Source" readout:_sourceValue],
        [self rowNamed:@"Timing" readout:_timingValue],
        [self rowNamed:@"Lines" readout:_linesValue],
    ]];
    rows.axis = UILayoutConstraintAxisVertical;
    rows.spacing = 12;
    rows.translatesAutoresizingMaskIntoConstraints = NO;

    UIView *card = [UIView new];
    card.backgroundColor = SGCardBackground();
    card.layer.cornerRadius = 14;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    [card addSubview:rows];
    [NSLayoutConstraint activateConstraints:@[
        [rows.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
        [rows.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-14],
        [rows.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:16],
        [rows.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-16],
    ]];
    return card;
}

- (UIView *)offsetBlock {
    UILabel *title = label(@"Timing offset", SGTitleFont(), UIColor.whiteColor);
    _offsetValue = label(@"", [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightRegular], SGGrey());
    _offsetValue.textAlignment = NSTextAlignmentRight;
    UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[title, _offsetValue]];
    head.axis = UILayoutConstraintAxisHorizontal;
    head.alignment = UIStackViewAlignmentFirstBaseline;
    head.spacing = 12;

    _dial = [UISlider new];
    _dial.minimumValue = -5;
    _dial.maximumValue = 5;
    _dial.continuous = YES;
    _dial.minimumTrackTintColor = SGGreen();
    _dial.accessibilityLabel = @"Timing offset";
    [_dial addTarget:self action:@selector(dialMoved) forControlEvents:UIControlEventValueChanged];

    _reset = [UIButton buttonWithType:UIButtonTypeSystem];
    [_reset setTitle:@"Reset" forState:UIControlStateNormal];
    [_reset setTitleColor:SGGreen() forState:UIControlStateNormal];
    _reset.titleLabel.font = SGTitleFont();
    [_reset addTarget:self action:@selector(resetTapped) forControlEvents:UIControlEventTouchUpInside];

    UILabel *note = label(@"Shifts every line of this song. A source running ahead of the music needs a negative offset.", SGSubtitleFont(), SGGrey());

    UIStackView *block = [[UIStackView alloc] initWithArrangedSubviews:@[head, _dial, _reset, note]];
    block.axis = UILayoutConstraintAxisVertical;
    block.spacing = 8;
    block.alignment = UIStackViewAlignmentFill;
    [block setCustomSpacing:2 afterView:_dial];
    [block setCustomSpacing:12 afterView:_reset];
    return block;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    if (self.navigationController) {
        self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                              target:self action:@selector(done)];
    }

    _scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    _scroll.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scroll.alwaysBounceVertical = YES;
    _scroll.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentAlways;
    [self.view addSubview:_scroll];

    UILabel *heading = label(@"Lyrics source", [UIFont systemFontOfSize:28 weight:UIFontWeightBold], UIColor.whiteColor);
    _subtitleLabel = label([self subtitleFor:self.trackID], [UIFont systemFontOfSize:15 weight:UIFontWeightRegular], SGGrey());

    _content = [[UIStackView alloc] initWithArrangedSubviews:@[
        heading, _subtitleLabel, [self card], [self offsetBlock],
    ]];
    _content.axis = UILayoutConstraintAxisVertical;
    _content.spacing = 18;
    _content.translatesAutoresizingMaskIntoConstraints = NO;
    [_scroll addSubview:_content];
    [NSLayoutConstraint activateConstraints:@[
        [_content.topAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.topAnchor constant:20],
        [_content.bottomAnchor constraintEqualToAnchor:_scroll.contentLayoutGuide.bottomAnchor constant:-28],
        [_content.leadingAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.leadingAnchor constant:20],
        [_content.trailingAnchor constraintEqualToAnchor:_scroll.frameLayoutGuide.trailingAnchor constant:-20],
    ]];

    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(offsetChanged:) name:SGRLyricsOffsetDidChangeNotification object:nil];
    // The timing piece: what timing these lines have, a re-ask, and the auto switch. The ML sync
    // steps Chroma's piece also has need the alignment model, which the mod does not ship.
    SGRLyricsTimingPiece *timing = [[SGRLyricsTimingPiece alloc] initWithFrame:CGRectMake(0, 0, 320, [SGRLyricsTimingPiece height])];
    timing.trackID = self.trackID;
    timing.host = self;
    [_content addArrangedSubview:timing];
    [timing.heightAnchor constraintEqualToConstant:[SGRLyricsTimingPiece height]].active = YES;
    [self refresh];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self refresh];
}

#pragma mark - values

- (void)refresh {
    _subtitleLabel.text = [self subtitleFor:self.trackID];
    NSString *source = SGLyricsCreditFor(self.trackID);
    _sourceValue.text = source.length ? source : @"Spotify";
    NSArray<SGKaraokeLine *> *lines = SGKaraokeLinesForTrack(self.trackID);
    switch (SGKaraokeLinesTiming(lines)) {
        case SGKaraokeTimingWords: _timingValue.text = @"Word by word"; break;
        case SGKaraokeTimingLine: _timingValue.text = @"Line by line"; break;
        case SGKaraokeTimingNone: _timingValue.text = lines.count ? @"No timing" : @"Not loaded"; break;
    }
    _linesValue.text = lines.count ? @(lines.count).stringValue : @"-";
    [self showOffset:SGRLyricsOffsetForTrack(self.trackID)];
}

- (void)showOffset:(double)seconds {
    _offsetValue.text = fabs(seconds) < 0.005 ? @"None" : [NSString stringWithFormat:@"%+.2f s", seconds];
    _dial.value = (float)MAX(_dial.minimumValue, MIN(_dial.maximumValue, seconds));
    _reset.enabled = fabs(seconds) >= 0.005;
}

#pragma mark - the dial

// The dial works in 50 ms steps, the finest a by-ear offset can be set.
- (void)dialMoved {
    double seconds = round(_dial.value * 20) / 20;
    SGRSetLyricsOffsetForTrack(self.trackID, seconds);
}

- (void)resetTapped {
    SGRResetLyricsOffsetForTrack(self.trackID);
}

- (void)offsetChanged:(NSNotification *)note {
    if (note.object && ![note.object isEqual:self.trackID]) return;
    [self showOffset:SGRLyricsOffsetForTrack(self.trackID)];
}

- (void)done {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
