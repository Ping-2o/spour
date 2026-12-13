// The Adjust lyrics page (LyricsAdjustPage.h): the look's values as sliders and switches, a preset
// that sets them all at once, and the source sheet for the playing track. The rows read and write
// LyricsLook.h's keys, so a change shows in the lyrics at once.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"
#import "LyricsAdjustPage.h"
#import "LyricsGlyphHold.h"
#import "LyricsLook.h"
#import "LyricsOutputNote.h"
#import "LyricsParamControl.h"
#import "LyricsPreview.h"
#import "LyricsShader.h"
#import "LyricsShaderRows.h"
#import "LyricsShaderStore.h"
#import "LyricsSourcesSheet.h"

static NSString *percent(double value) {
    return [NSString stringWithFormat:@"%.0f%%", value * 100];
}

// A slider over one of the look's fields, from 0 to 1 unless told otherwise.
static SGModRow *lookSlider(NSString *title, NSString *field, double minimum, double maximum, double step) {
    return SGSliderRow(title, nil, minimum, maximum, step, ^double {
        NSDictionary<NSString *, NSNumber *> *defaults = SGRLyricsLookDefaults();
        return SGRLyricsLookValue(field, defaults[field].doubleValue);
    }, ^(double value) {
        SGRSetLyricsLookValue(field, value);
    }, ^NSString *(double value) {
        return percent(value);
    });
}

// Unsung words are stored as how much they are dimmed; the row reads as how bright they are.
static SGModRow *unsungRow(void) {
    return SGWithSymbol(SGSliderRow(@"Unsung brightness", nil, 0, 1, 0.05, ^double {
        return 1 - SGRLyricsLookValue(@"dim", 0.45);
    }, ^(double value) {
        SGRSetLyricsLookValue(@"dim", 1 - value);
    }, ^NSString *(double value) {
        return percent(value);
    }), @"circle.dotted");
}

// The switch rows store their own bool under the key, so the row only has to tell the views to read
// the look again.
static SGModRow *lookSwitch(NSString *title, NSString *key) {
    SGModRow *row = SGOptionRow(title, nil, key);
    row.changed = ^(BOOL on) {
        [NSNotificationCenter.defaultCenter postNotificationName:SGRLyricsLookDidChangeNotification object:nil];
    };
    return row;
}

static SGModRow *presetRow(void) {
    SGModRow *row = SGChoiceRow(@"Preset", nil, SGRKeyLyricsLookStyle, @[@"Subtle", @"Default", @"Bold"], 1);
    NSString *(^name)(void) = row.value;
    row.value = ^NSString *{
        return SGRLyricsLookFlag(@"styleOwn", NO) ? @"Custom" : name();
    };
    row.chosen = ^(NSInteger index) { SGRApplyLyricsLookPreset(index); };
    return SGWithSymbol(row, @"slider.horizontal.3");
}

// The sheet for the track playing now: its source, its timing, and the offset dial.
static SGModRow *sourceRow(void) {
    return SGWithSymbol(SGActionRow(@"Source & timing", @"Where the lines came from, and their offset", ^{
        NSString *track = SGKaraokePlayingTrack();
        if (!track.length) return;
        SGRLyricsSourcesSheet *sheet = [[SGRLyricsSourcesSheet alloc] initWithTrack:track];
        UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:sheet];
        if (nav.sheetPresentationController) {
            nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent,
                                                        UISheetPresentationControllerDetent.largeDetent];
        }
        [SGTopController() presentViewController:nav animated:YES completion:nil];
    }), @"clock.arrow.circlepath");
}

static NSArray<SGModSection *> *lookSections(void) {
    return @[
        SGNotedSection(@"Look", @[
            presetRow(),
            SGWithSymbol(lookSlider(@"Size", @"size", 0.6, 1.6, 0.05), @"textformat.size"),
            SGWithSymbol(lookSlider(@"Other text size", @"otherScale", 0.4, 1.2, 0.05), @"textformat"),
            SGWithSymbol(lookSlider(@"Line spacing", @"spacing", 0.6, 2, 0.05), @"arrow.up.and.down.text.horizontal"),
            SGWithSymbol(lookSlider(@"Glow", @"glow", 0, 1, 0.05), @"sun.max"),
            SGWithSymbol(lookSlider(@"Glow spread", @"glowSpread", 0, 1, 0.05), @"sun.max.circle"),
            SGWithSymbol(lookSlider(@"Wave", @"wave", 0, 1, 0.05), @"waveform"),
            SGWithSymbol(lookSlider(@"Blur", @"blur", 0, 1, 0.05), @"drop"),
            SGWithSymbol(lookSlider(@"Smoothness", @"smoothness", 0, 1, 0.05), @"scribble.variable"),
            SGWithSymbol(lookSlider(@"Fade", @"fade", 0, 1, 0.05), @"circle.lefthalf.filled"),
            SGWithSymbol(lookSlider(@"Cascade", @"cascade", 0, 1, 0.05), @"square.stack.3d.down.right"),
            unsungRow(),
            SGWithSymbol(lookSlider(@"Word lift", @"lift", 0, 1, 0.05), @"arrow.up.right"),
            SGWithSymbol(lookSlider(@"Backing vocal", @"backingAlpha", 0, 1, 0.05), @"quote.bubble"),
            SGWithSymbol(lookSlider(@"Backing size", @"backingScale", 0.4, 1.2, 0.05), @"quote.bubble.fill"),
        ], @"What the redesign's lyrics look like. A preset sets everything at once; the rows under it fine-tune it."),
        SGNotedSection(@"Timing", @[
            SGWithSymbol(lookSlider(@"Sync", @"sync", 0, 1, 0.05), @"metronome"),
            lookSwitch(@"Sync to audio output", SGRKeyLyricsLookSyncByOutput),
            sourceRow(),
        ], @"The look changes the lyrics as you set it. A song's offset lasts for that song."),
        SGSection(@"Shader", @[
            SGRLyricsShaderStoreRow(),
            SGRLyricsParamsRow(),
            [SGRLyricsShaderNoteRow new],
        ]),
    ];
}

@implementation SGRLyricsAdjustPage {
    SGRLyricsGlyphHold *_hold;   // the gesture's delegate is weak, so the page keeps it
}
- (instancetype)init {
    if (!(self = [super initWithTitle:@"Adjust lyrics" intro:nil sections:lookSections() footer:nil])) return nil;
    return self;
}

// The preview sits above the rows, the way Chroma pins one: the fluid, the shader over it and the
// track named, redrawn as each slider moves it.
- (void)viewDidLoad {
    [super viewDidLoad];
    SGRLyricsPreview *preview = [[SGRLyricsPreview alloc] initWithPart:SGLyrPartLyrics];
    preview.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [preview lookChanged];
    self.tableView.tableHeaderView = preview;
    // Holding the preview lights the whole song instead of sweeping it (LyricsGlyphHold).
    preview.shader.userInteractionEnabled = YES;
    _hold = [SGRLyricsGlyphHold new];
    _hold.glyph = preview.shader;
    UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:_hold action:@selector(held:)];
    press.minimumPressDuration = 0.3;
    press.delegate = _hold;
    [preview.shader addGestureRecognizer:press];
    SGRLyricsOutputNote *note = [[SGRLyricsOutputNote alloc] initWithFrame:CGRectMake(0, 0, self.tableView.bounds.size.width, [SGRLyricsOutputNote height])];
    note.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.tableView.tableFooterView = note;
}
@end

SGModRow *SGRLyricsAdjustRow(void) {
    return SGWithSymbol(SGPageRow(@"Adjust lyrics", ^UIViewController *{ return [SGRLyricsAdjustPage new]; }),
                        @"slider.horizontal.3");
}
