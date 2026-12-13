// The artist redesign's settings: what the page shows and what it leaves out, over a small artist page
// that draws the switches as they change. Each row is read at launch by the file that owns it
// (ArtistField.x, ArtistSections.x, ArtistLiked.x, ArtistAbout.x, ArtistHeader.x), so a change here
// needs a restart like every other switch -- the preview is the exception, and shows it at once.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Artist.h"

// SGModPage gives no way to add a view of one's own, but its table is a plain UITableView: the preview
// is the table's header, in a container that keeps it inset and as wide as the table.
@interface SGRArtistSettingsController : SGModPage
- (instancetype)initWithSections:(NSArray<SGModSection *> *)sections preview:(UIView *)preview;
@end

@implementation SGRArtistSettingsController {
    UIView *_header, *_preview;
}

- (instancetype)initWithSections:(NSArray<SGModSection *> *)sections preview:(UIView *)preview {
    if (!(self = [super initWithTitle:@"Artists" intro:nil sections:sections footer:nil])) return nil;
    _preview = preview;
    return self;
}

- (void)layPreview {
    CGFloat width = CGRectGetWidth(self.tableView.bounds);
    CGFloat height = [SGRArtistPreviewCard wantedHeight];
    if (CGRectGetWidth(_header.frame) == width) return;
    _header.frame = CGRectMake(0, 0, width, height + 24);
    _preview.frame = CGRectMake(16, 8, width - 32, height);
    // Set again so the table takes the new height.
    self.tableView.tableHeaderView = _header;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _header = [UIView new];
    _header.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _preview.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_header addSubview:_preview];
    [self layPreview];
}

- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    [self layPreview];
}

@end

UIViewController *SGRArtistSettingsPage(void) {
    SGRArtistPreviewCard *preview = [SGRArtistPreviewCard new];
    void (^refresh)(void) = ^{ [preview conditionsChanged]; };
    SGModRow * (^switched)(SGModRow *) = ^SGModRow *(SGModRow *row) {
        row.changed = ^(BOOL on) { refresh(); };
        return row;
    };
    SGModRow *likedStyle = SGChoiceRow(@"Style", @"The row above Popular", SGRKeyArtistLikedStyle,
                                       @[@"Heart and count", @"Covers and count", @"Covers, count and chevron"], 1);
    likedStyle.chosen = ^(NSInteger index) { refresh(); };

    NSArray<SGModSection *> *sections = @[
        SGSection(@"Tabs", @[
            switched(SGSwitchRow(@"Hide the Music / Video / Merch strip", @"The Music list is the page", SGRKeyArtistHideTabs)),
        ]),
        SGSection(@"Header", @[
            switched(SGHideRow(@"Monthly listeners in About", @"Under the name otherwise", SGRKeyArtistListenersInAbout)),
            switched(SGOptionRow(@"Accent Play button", @"The accent colour instead of white", SGRKeyArtistAccentPlay)),
            switched(SGSwitchRow(@"Animate the photo", @"A slow drift while the page is open", SGRKeyArtistMotion)),
        ]),
        SGNotedSection(@"Liked songs", @[
            likedStyle,
        ], nil),
        SGNotedSection(@"Music list", @[
            SGChoiceRow(@"Artist pick layout", @"The card under the header", SGRKeyArtistMusicLayout,
                        @[@"On a card", @"Spotify's own row"], 0),
            switched(SGSwitchRow(@"Hide music videos", @"Their shelves and carousels", SGRKeyArtistHideVideos)),
            switched(SGOptionRow(@"Releases in rows", @"Albums under their year, from Spotify's carousel", SGRKeyArtistReleaseShelves)),
            switched(SGHideRow(@"Artist pick", @"The pinned card", SGRKeyArtistHidePick)),
            switched(SGHideRow(@"Release countdown", @"The pre-save of the next release", SGRKeyArtistHideCountdown)),
            switched(SGHideRow(@"About", @"The biography card", SGRKeyArtistHideAbout)),
        ], nil),
    ];
    return [[SGRArtistSettingsController alloc] initWithSections:sections preview:preview];
}
