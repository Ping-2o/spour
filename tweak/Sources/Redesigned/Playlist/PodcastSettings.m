// The podcast switches, in Mod Settings while the redesign is on (Podcast.h): the
// spotifyglass.redesign.podcast.* keys PodcastPage.x, PodcastPage.m and the player's stage content read.
// The native look has no podcast page of its own, so there is no second copy of these keys.
//
// The page's header carries the restart note and an SGRPodcastSettingsPreview, so a switch's effect on
// the show's colour is in sight while the page is open (the preview follows the field colour).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Podcast.h"
#import "PodcastParts.h"

@interface SGRPodcastSettingsBody : SGModPage
@end

@implementation SGRPodcastSettingsBody {
    UIView *_header;
    UILabel *_note;
    SGRPodcastSettingsPreview *_preview;
    CGFloat _width;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _header = [UIView new];
    _note = [UILabel new];
    _note.text = SGRestartNote;
    _note.font = [UIFont systemFontOfSize:13];
    _note.textColor = [UIColor colorWithWhite:1 alpha:0.65];
    _note.numberOfLines = 0;
    _preview = [SGRPodcastSettingsPreview new];
    [_header addSubview:_note];
    [_header addSubview:_preview];
    self.tableView.tableHeaderView = _header;
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    if (width <= 0) return;
    CGFloat inset = 16, side = 96;
    CGSize note = [_note sizeThatFits:CGSizeMake(width - inset * 2, CGFLOAT_MAX)];
    CGFloat height = 12 + note.height + 12 + side + 12;
    _note.frame = CGRectMake(inset, 12, width - inset * 2, note.height);
    _preview.frame = CGRectMake(inset, 12 + note.height + 12, width - inset * 2, side);
    if (width == _width && CGRectGetHeight(_header.frame) == height) return;
    _width = width;
    _header.frame = CGRectMake(0, 0, width, height);
    self.tableView.tableHeaderView = _header;
}

@end

UIViewController *SGRPodcastSettingsPage(void) {
    return [[SGRPodcastSettingsBody alloc] initWithTitle:@"Podcasts" intro:nil sections:@[
        SGSection(@"Pages", @[
            SGSwitchRow(@"Redesigned podcast pages", @"Shows and episodes in the Music app's layout", SGRKeyPodcastPages),
            SGSwitchRow(@"Full screen cover", @"The show's cover across the top of the page", SGRKeyPodcastFullCover),
            SGSwitchRow(@"Glass controls", @"The header's buttons in Liquid Glass", SGRKeyPodcastGlassControls),
            SGSwitchRow(@"Episodes, About and More Like This tabs", @"Keep the tabs; off leaves the sections in one page",
                        SGRKeyPodcastTabs),
        ]),
        SGSection(@"Episode rows", @[
            SGSwitchRow(@"Episode pictures", @"The thumbnail beside each episode", SGRKeyPodcastEpisodePictures),
            SGChoiceRow(@"Description lines", @"How much of an episode's summary shows", SGRKeyPodcastDescriptionLines,
                        @[@"None", @"2 lines", @"3 lines", @"4 lines"], 1),
            SGOptionRow(@"Played episodes", @"Dim the episodes already played", SGRKeyPodcastPlayed),
        ]),
        SGSection(@"What a page drops", @[
            SGHideRow(@"Best place to start", nil, SGRKeyPodcastHideBestPlace),
            SGHideRow(@"Ratings", nil, SGRKeyPodcastHideRatings),
            SGHideRow(@"Host recommendations", nil, SGRKeyPodcastHideHostPicks),
            SGHideRow(@"More like this", nil, SGRKeyPodcastHideMoreLike),
            SGHideRow(@"Comments", nil, SGRKeyPodcastHideComments),
        ]),
        SGSection(@"Episode player", @[
            SGOptionRow(@"Speed and sleep timer beside the controls", nil, SGRKeyPodcastPlayerToolsBeside),
            SGSwitchRow(@"Chapters on the progress bar", nil, SGRKeyPodcastPlayerChapterBar),
            SGSwitchRow(@"Transcript button", nil, SGRKeyPodcastPlayerTranscript),
        ]),
    ] footer:nil];
}
