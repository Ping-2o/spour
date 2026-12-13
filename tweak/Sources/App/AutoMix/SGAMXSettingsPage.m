// AutoMix (Mod Settings > AutoMix). The keys are Shared/AutoMix/SGAMXAutoMix.h; every switch here is
// read at launch, so the page's intro says a restart is needed. The planner's status is read from
// the satellite loader, which only tries to load it when the row asks.
#import "SGAMXSettingsPage.h"
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/AutoMix/SGAMXAutoMix.h"
#import "Shared/AutoMix/SGAutoMixCrossfade.h"
#import "Shared/AutoMix/SGAutoMixInfoView.h"
#import "Shared/AutoMix/SGAutoMixLoader.h"
#import "Shared/AutoMix/SGAutoMixPreview.h"

static NSArray<NSString *> *modeNames(void) {
    return @[@"None", @"Auto"];
}

static NSArray<NSString *> *styleNames(void) {
    return @[@"Beat-matched", @"Crossfade", @"Blend"];
}

static NSArray<NSString *> *effectNames(void) {
    return @[@"Apple's curve effects", @"Spotify's DJ effects"];
}

// A small sheet for the preview and the info panel, which are views, not pages.
@interface SGAMXSheetController : UIViewController
@end

@implementation SGAMXSheetController
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemDone
                                                                                           target:self
                                                                                           action:@selector(done)];
}

- (void)done {
    [self dismissViewControllerAnimated:YES completion:nil];
}
@end

static void SGAMXPresent(UIView *view, NSString *title, CGFloat height) {
    SGAMXSheetController *sheet = [SGAMXSheetController new];
    sheet.title = title;
    [sheet.view layoutIfNeeded];
    view.frame = CGRectMake(16, 16, sheet.view.bounds.size.width - 32, height);
    view.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [sheet.view addSubview:view];
    UINavigationController *navigation = [[UINavigationController alloc] initWithRootViewController:sheet];
    navigation.modalPresentationStyle = UIModalPresentationPageSheet;
    [SGTopController() presentViewController:navigation animated:YES completion:nil];
}

UIViewController *SGAMXSettingsPage(void) {
    SGModRow *on = SGOptionRow(@"AutoMix", @"Mix one song into the next with Apple's planner", SGKeyAutoMixEnabled);
    SGModRow *mode = SGChoiceRow(@"Mode", @"What the transition follows", SGKeyAutoMixMode, modeNames(), 1);
    SGModRow *style = SGChoiceRow(@"Style", @"How the two songs meet", SGKeyAutoMixStyle, styleNames(), 0);
    SGModRow *effects = SGChoiceRow(@"Effects", @"Whose effect set the mix uses", SGKeyAutoMixEffects, effectNames(), 0);

    SGModRow *length = SGSliderRow(@"Blend length", @"Seconds the two songs overlap", 1, 30, 1,
                                   ^double { return SGInt(SGKeyAutoMixLength, 8); },
                                   ^(double value) { SGSetInt(SGKeyAutoMixLength, (NSInteger)value); },
                                   ^NSString *(double value) { return [NSString stringWithFormat:@"%ld s", (long)value]; });

    SGModRow *nativeStyles = SGSwitchRow(@"Native styles", @"Use Spotify's own style catalogue",
                                         SGKeyAutoMixNativeStyles);
    SGModRow *crossfade = SGSwitchRow(@"Set Spotify's crossfade", @"Hold Spotify's crossfade at the blend length",
                                     SGKeyAutoMixCrossfadeSetting);
    SGModRow *artwork = SGSwitchRow(@"Artwork moves with the mix", nil, SGKeyAutoMixArtwork);
    SGModRow *progress = SGSwitchRow(@"Transitions in the progress bar", nil, SGKeyAutoMixShowProgress);
    SGModRow *queue = SGSwitchRow(@"Transitions in the queue", nil, SGKeyAutoMixShowQueue);
    SGModRow *info = SGSwitchRow(@"Transition info", @"A panel with what the planner chose", SGKeyAutoMixInfo);

    SGModRow *previewRow = SGActionRow(@"Preview", @"The transition these settings describe", ^{
        SGAutoMixPreview *preview = [[SGAutoMixPreview alloc] initWithFrame:CGRectZero];
        [preview show:YES];
        SGAMXPresent(preview, @"Preview", 150);
    });
    SGModRow *infoRow = SGActionRow(@"Transition info", @"What AutoMix is doing now", ^{
        SGAutoMixInfoView *panel = [[SGAutoMixInfoView alloc] initWithFrame:CGRectZero];
        SGAMXPresent(panel, @"Transition info", 110);
    });

    SGModRow *planner = SGStatRow(@"Planner", ^NSString * {
        NSString *reason = nil;
        return SGAutoMixReady(&reason) ? @"Ready" : (reason.length ? reason : @"Unavailable");
    });
    SGModRow *crossfadeValue = SGStatRow(@"Crossfade held", ^NSString * {
        NSInteger applied = [SGAutoMixCrossfade shared].applied;
        return applied > 0 ? [NSString stringWithFormat:@"%ld ms", (long)applied] : @"Spotify's";
    });
    SGModRow *last = SGStatRow(@"Last plan", ^NSString * {
        NSString *json = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyAutoMixLastPlan];
        if (!json.length) return @"None";
        NSData *data = [json dataUsingEncoding:NSUTF8StringEncoding];
        id plan = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
        return [plan isKindOfClass:NSDictionary.class]
            ? [NSString stringWithFormat:@"%lu keys", (unsigned long)[plan count]] : @"None";
    });

    return [[SGModPage alloc] initWithTitle:@"AutoMix" intro:SGRestartNote sections:@[
        SGSection(nil, @[on, mode]),
        SGSection(@"Transition", @[style, length, effects, nativeStyles]),
        SGSection(@"Spotify", @[crossfade]),
        SGSection(@"Showing", @[artwork, progress, queue, info, previewRow, infoRow]),
        SGSection(@"Status", @[planner, crossfadeValue, last]),
    ] footer:nil];
}
