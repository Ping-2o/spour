// The Live Activity page (App/ModSettings.x links it from the root, under either look).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "LiveActivity.h"
#import "LiveActivityPreview.h"

static NSArray<NSString *> *viewNames(void) {
    return @[@"Lyrics", @"Queue", @"Control menu"];
}

static NSArray<NSString *> *textSizeNames(void) {
    return @[@"Small", @"Medium", @"Large"];
}

static NSArray<NSString *> *alignmentNames(void) {
    return @[@"Left", @"Centered"];
}

UIViewController *SGLiveActivitySettingsPage(void) {
    SGModRow *on = SGOptionRow(@"Live Activity", nil, SGKeyLiveActivity);
    on.changed = ^(BOOL value) { SGSetLiveActivityEnabled(value); };
    SGModRow *view = SGChoiceRow(@"Shows", nil, SGKeyLiveActivityView, viewNames(), SGLiveActivityLyrics);

    SGModRow *textSize = SGChoiceRow(@"Text size", nil, SGKeyLiveActivityTextSize, textSizeNames(), 1);
    SGModRow *alignment = SGChoiceRow(@"Alignment", nil, SGKeyLiveActivityAlignment, alignmentNames(), 0);

    // Read on every tick, so each one applies without a restart.
    SGModRow *artwork = SGSwitchRow(@"Cover art", @"The playing track's cover, small enough for the card.", SGKeyLiveActivityArtwork);
    SGModRow *colors = SGSwitchRow(@"Cover colours", @"Tint the card with the colours of the cover.", SGKeyLiveActivityColors);
    SGModRow *progress = SGSwitchRow(@"Progress bar", @"How far into the track it is.", SGKeyLiveActivityProgress);
    SGModRow *translation = SGSwitchRow(@"Translation", @"The line's translation under it.", SGKeyLiveActivityTranslation);

    // The line the card shows now, read when the row is drawn.
    SGLiveActivityLyricsRow *now = [SGLiveActivityLyricsRow new];
    now.title = @"Now showing";

    SGModPage *page = [[SGModPage alloc] initWithTitle:@"Live Activity" intro:nil sections:@[
        SGSection(nil, @[on, view]),
        SGSection(@"Lyrics", @[now, textSize, alignment, translation]),
        SGSection(@"Card", @[artwork, colors, progress]),
    ] footer:nil];
    // The lock screen mock above the rows, as tall as its card and a margin.
    SGLiveActivityPreview *preview = [[SGLiveActivityPreview alloc] initWithFrame:CGRectMake(0, 0, 320, 132)];
    page.tableView.tableHeaderView = preview;
    return page;
}

NSString *SGLiveActivitySummary(void) {
    if (!SGFlag(SGKeyLiveActivity, NO)) return @"Off";
    NSInteger index = SGInt(SGKeyLiveActivityView, SGLiveActivityLyrics);
    NSArray<NSString *> *names = viewNames();
    return index >= 0 && index < (NSInteger)names.count ? names[index] : names.firstObject;
}
