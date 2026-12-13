#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Album.h"
#import "AlbumPreview.h"

// The Albums page with the album preview on top. SGModPage has no preview row, so the preview is the
// table's header view, and every row asks it to draw again once its switch or choice is stored -- the
// page reloads its rows, and the header is not one of them.
@interface SGRAlbumSettingsPageController : SGModPage
@property (nonatomic, strong) SGRAlbumPreviewCard *preview;
@end

@implementation SGRAlbumSettingsPageController

- (void)viewDidLoad {
    [super viewDidLoad];
    if (!self.preview) self.preview = [[SGRAlbumPreviewCard alloc] initFrom:0];
    self.preview.frame = CGRectMake(0, 0, CGRectGetWidth(self.tableView.bounds), 240);
    self.preview.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    self.tableView.tableHeaderView = self.preview;
    [self.preview firstShown];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    // A choice is stored on its own list page; coming back is the first pass that sees it.
    [self.preview layoutPage:NO];
}

@end

UIViewController *SGRAlbumSettingsPage(void) {
    SGRAlbumPreviewCard *preview = [[SGRAlbumPreviewCard alloc] initFrom:0];
    NSArray<SGModSection *> *sections = @[
        SGNotedSection(@"Header", @[
            SGChoiceRow(@"Cover", @"How the cover runs across the top", SGRKeyAlbumCover, @[@"Full screen", @"With CD"], 0),
            SGSwitchRow(@"Full screen cover", @"The cover past the header's edges", SGRKeyAlbumFullCover),
            SGSwitchRow(@"CD", @"A disc behind the cover", SGRKeyAlbumDisc),
            SGSwitchRow(@"Silver CD when there is no print", @"For albums without their own disc art", SGRKeyAlbumDiscFallback),
            SGSwitchRow(@"Slide out on open", @"The disc leaves the sleeve as the page opens", SGRKeyAlbumDiscSlide),
            SGSwitchRow(@"Shine follows tilt", @"The disc's light turns with the phone", SGRKeyAlbumDiscTilt),
            SGSwitchRow(@"Animated cover on the CD", @"Apple Music's, where the album has one", SGRKeyAlbumDiscMotion),
            SGChoiceRow(@"Style", @"What the header puts where", SGRKeyAlbumHeaderStyle,
                        @[@"Cover", @"Round Play", @"Play on the right"], 0),
            SGSwitchRow(@"Controls in Liquid Glass", @"The header's buttons on glass", SGRKeyAlbumGlassControls),
            SGSwitchRow(@"Play in the page's accent colour", @"Rather than white", SGRKeyAlbumAccentPlay),
            SGSwitchRow(@"Artist picture", @"Beside the artist's name", SGRKeyAlbumArtistPicture),
            SGSwitchRow(@"Title as logo", @"The album's logo in place of its name, where it has one", SGRKeyAlbumLogos),
            SGSwitchRow(@"Animated cover", @"Apple Music's, where the album has one", SGRKeyAnimatedCovers),
        ], @"The redesign is Liquid Glass: it needs iOS 26. Nothing is downloaded in Low Data or Low Power Mode."),
        SGNotedSection(@"Sources", @[
            SGChoiceRow(@"Cover sources", @"What the cover can be", SGRKeyAlbumCoverSources,
                        @[@"Apple Music, then community", @"Community, then Apple Music", @"Spotify's own cover"], 0),
            SGChoiceRow(@"Logo sources", @"What the title's logo can be", SGRKeyAlbumLogoSources,
                        @[@"Community, then your own", @"Your own, then community", @"Spotify's own"], 0),
            SGSwitchRow(@"Looks", @"Hold the cover to pick a Look others made", SGRKeyAlbumLooks),
        ], @"Hold an album's cover to pick another one, which always comes first. Spotify's cover shows when none has one."),
        SGNotedSection(@"Track list", @[
            SGSwitchRow(@"Track numbers", nil, SGRKeyAlbumTrackNumbers),
            SGChoiceRow(@"Play count", @"Where a track's plays show", SGRKeyAlbumPlayCounts,
                        @[@"Off", @"Under title", @"In menu"], 0),
            SGHideRow(@"Hide album artists", @"Featured artists stay visible", SGRKeyHideAlbumArtists),
            SGHideRow(@"Hide all track artists", @"Including featured artists", SGRKeyHideAllAlbumArtists),
            SGHideRow(@"Hide explicit tags", @"Next to track artists", SGRKeyHideExplicitAlbumTags),
        ], nil),
        SGNotedSection(@"Album notes", @[
            SGHideRow(@"Hide the notes", @"The editors' notes on the page", SGRKeyAlbumHideNotes),
            SGChoiceRow(@"Where they sit", nil, SGRKeyAlbumNotesPlace, @[@"Under Play", @"Under tracks"], 0),
        ], @"The notes are Spotify's own text; the redesign reads them off the page and never fetches anything."),
        SGNotedSection(@"Under the tracks", @[
            SGSwitchRow(@"Hide more by the artist", nil, SGRKeyAlbumHideMoreBy),
            SGSwitchRow(@"Hide related music videos", nil, SGRKeyAlbumHideVideos),
            SGSwitchRow(@"Hide concerts", nil, SGRKeyAlbumHideConcerts),
            SGSwitchRow(@"Hide merch", nil, SGRKeyAlbumHideMerch),
            SGSwitchRow(@"Hide you might also like", nil, SGRKeyAlbumHideYouMightLike),
        ], @"The album's own line and its copyright always stay. The headings are Spotify's, in English: a section titled in another language is hidden whatever the switches say."),
    ];
    for (SGModSection *section in sections) {
        for (SGModRow *row in section.rows) {
            row.changed = ^(BOOL on) { [preview layoutPage:YES]; };
            row.chosen = ^(NSInteger index) { [preview layoutPage:YES]; };
        }
    }
    SGRAlbumSettingsPageController *page =
        [[SGRAlbumSettingsPageController alloc] initWithTitle:@"Albums" intro:nil sections:sections footer:nil];
    page.preview = preview;
    return page;
}
