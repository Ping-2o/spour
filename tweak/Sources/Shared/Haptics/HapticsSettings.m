// The Vibrations sections of the Player page, under either look (App/Pages.m puts them there): a card
// per switch, the way the Audio effects page has one per effect, each opening out into its settings while
// its switch is on. Controls has its strength; Music Haptics its strength and what it follows, a choice
// that also says whether the rumble plays, rather than a switch of its own that one choice would leave
// with nothing to do.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "VibrationsScene.h"
#import "Haptics.h"

static NSString *const kMusicHapticsInfo = @"The iPhone taps along with the drums and rumbles under the bass of whatever Spotify is playing, worked out from the sound as it plays, much like Music Haptics in Apple Music.\n\nIt follows the sound this iPhone plays, through its speaker or headphones, while Spotify is playing — on screen or in the background, the way Apple Music's Music Haptics follows its music onto the lock screen. A song playing on another device through Connect has no sound here to follow.";

static NSArray<NSString *> *followsNames(void) {
    return @[@"Everything", @"Beat", @"Bass"];
}

static NSArray<NSString *> *followsNotes(void) {
    return @[@"A tap on each kick and snare, and a rumble under the bass",
             @"A tap on each kick and snare, no rumble",
             @"A tap on each kick, and a rumble under the bass"];
}

static void strengthRange(NSString *key, NSInteger *minimum, NSInteger *maximum) {
    BOOL music = [key isEqualToString:SGKeyMusicStrength];
    *minimum = music ? SGMusicStrengthMin : SGControlStrengthMin;
    *maximum = music ? SGMusicStrengthMax : SGControlStrengthMax;
}

double SGHapticsStrength(NSString *key) {
    NSInteger minimum, maximum;
    strengthRange(key, &minimum, &maximum);
    return MAX(minimum, MIN(maximum, SGInt(key, 100))) / 100.0;
}

SGMusicFollows SGMusicHapticsFollows(void) {
    NSInteger follows = SGInt(SGKeyMusicFollows, SGMusicFollowsEverything);
    return follows >= SGMusicFollowsEverything && follows <= SGMusicFollowsBass ? (SGMusicFollows)follows : SGMusicFollowsEverything;
}

// A percentage slider over a strength key, telling `changed` each step it stores.
static SGModRow *strengthRow(NSString *key, void (^changed)(void)) {
    NSInteger minimum, maximum;
    strengthRange(key, &minimum, &maximum);
    return SGSliderRow(@"Strength", nil, minimum, maximum, SGStrengthStep,
        ^double { return SGHapticsStrength(key) * 100; },
        ^(double value) {
            SGSetInt(key, lround(value));
            if (changed) changed();
        },
        ^NSString *(double value) { return [NSString stringWithFormat:@"%ld%%", lround(value)]; });
}

// The preview: the scene on a card, with what it is under it. It follows the song while Music
// Haptics plays (the analyzer's level and hits) and taps back when tapped.
@interface SGVibrationsPreviewController : UIViewController
@end

@implementation SGVibrationsPreviewController {
    SGVibrationsScene *_scene;
    SGVibrationsCardView *_card;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    self.title = @"Vibrations preview";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    _scene = [[SGVibrationsScene alloc] initWithFrame:CGRectZero];
    _scene.accent = SGGreen();
    _card = [[SGVibrationsCardView alloc] initWithScene:_scene];
    _card.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:_card];
    UILabel *caption = [UILabel new];
    caption.translatesAutoresizingMaskIntoConstraints = NO;
    caption.text = @"Following the song. Tap it to feel button taps";
    caption.font = SGSubtitleFont();
    caption.textColor = SGGrey();
    caption.textAlignment = NSTextAlignmentCenter;
    caption.numberOfLines = 0;
    [self.view addSubview:caption];
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [_card.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [_card.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [_card.topAnchor constraintEqualToAnchor:safe.topAnchor constant:16],
        [_card.heightAnchor constraintEqualToConstant:220],
        [caption.topAnchor constraintEqualToAnchor:_card.bottomAnchor constant:12],
        [caption.leadingAnchor constraintEqualToAnchor:_card.leadingAnchor],
        [caption.trailingAnchor constraintEqualToAnchor:_card.trailingAnchor],
    ]];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    [_card pinnedHeightChanged:CGRectGetHeight(self.view.bounds) * 0.5 full:CGRectGetHeight(self.view.bounds)];
}

@end

// A row that opens the preview as a sheet.
static SGModRow *SGVibrationsPreviewRow(void) {
    return SGWithSymbol(SGActionRow(@"Vibrations preview", @"Tap it to feel button taps", ^{
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:[SGVibrationsPreviewController new]];
        nav.modalPresentationStyle = UIModalPresentationPageSheet;
        [SGTopController() presentViewController:nav animated:YES completion:nil];
    }), @"waveform.path");
}

NSArray<SGModSection *> *SGVibrationsSections(void) {
    SGModRow *controls = SGSwitchRow(@"Controls", nil, SGKeyControlHaptics);
    SGModRow *controlStrength = strengthRow(SGKeyControlStrength, ^{
        // Felt as it is set: a tap at the new strength with each step.
        SGPlayFeedback(SGFeedbackAdd);
    });
    controlStrength.visible = ^BOOL { return SGEnabled(SGKeyControlHaptics); };

    SGModRow *music = SGOptionRow(@"Music Haptics", nil, SGKeyMusicHaptics);
    music.info = kMusicHapticsInfo;
    music.changed = ^(BOOL on) { SGSetMusicHapticsEnabled(on); };
    BOOL (^musicOn)(void) = ^BOOL { return SGFlag(SGKeyMusicHaptics, NO); };
    SGModRow *musicStrength = strengthRow(SGKeyMusicStrength, ^{ SGMusicHapticsSettingsChanged(); });
    musicStrength.visible = musicOn;
    SGModRow *follows = SGChoiceRow(@"Follows", nil, SGKeyMusicFollows, followsNames(), SGMusicFollowsEverything);
    follows.choiceNotes = followsNotes();
    follows.chosen = ^(NSInteger index) { SGMusicHapticsSettingsChanged(); };
    follows.visible = musicOn;
    SGModRow *background = SGSwitchRow(@"In the background", @"Keeps vibrating outside Spotify.", SGKeyMusicBackground);
    background.changed = ^(BOOL on) { SGMusicHapticsSettingsChanged(); };
    background.visible = musicOn;
    // The session reports the output's latency; this nudges it for headphones that don't, so the
    // taps land with the drums rather than after them.
    SGModRow *latency = SGSliderRow(@"Latency", nil, -100, 100, 5,
        ^double { return SGInt(SGKeyMusicLatency, 0); },
        ^(double value) {
            SGSetInt(SGKeyMusicLatency, lround(value));
            SGMusicHapticsSettingsChanged();
        },
        ^NSString *(double value) { return [NSString stringWithFormat:@"%+.0f ms", value]; });
    latency.hasNeutral = YES;
    latency.neutral = 0;
    latency.visible = musicOn;

    return @[
        SGSection(@"Vibrations", @[SGWithSymbol(controls, @"hand.tap"), controlStrength, SGVibrationsPreviewRow()]),
        SGSection(nil, @[SGWithSymbol(music, @"waveform"), musicStrength, follows, background, latency]),
    ];
}
