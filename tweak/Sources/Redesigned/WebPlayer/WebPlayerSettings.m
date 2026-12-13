// Web player: the settings page (WebPlayerSettings.h).
#import "WebPlayerSettings.h"
#import "Core/SGCore.h"
#import "Redesigned/Kit/SGRKit.h"
#import "Shared/WebPlayer/SGWebPlayerEngine.h"
#import "Shared/WebPlayer/SGWebPlayerState.h"
#import "Shared/WebPlayer/WebPlayer.h"
#import "Settings/SGPageStyle.h"
#import "SGWebPlayerCodeSheet.h"
#import "SGWebPlayerLinkCard.h"
#import "SGWebPlayerPreview.h"

#pragma mark Actions

static void SGWebPlayerCopyLink(void) {
    UIPasteboard.generalPasteboard.string = SGWebPlayerLink();
}

static void SGWebPlayerShareLink(void) {
    UIActivityViewController *share = [[UIActivityViewController alloc]
        initWithActivityItems:@[SGWebPlayerLink()] applicationActivities:nil];
    share.popoverPresentationController.sourceView = SGTopController().view;
    [SGTopController() presentViewController:share animated:YES completion:nil];
}

static void SGWebPlayerShowCode(void) {
    SGWebPlayerCodeSheet *sheet = [[SGWebPlayerCodeSheet alloc] initWithTitle:@"Web Player"];
    [SGTopController() presentViewController:sheet animated:YES completion:nil];
}

static void SGWebPlayerAskNewLink(void) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Make a new link?"
        message:@"Everyone watching now loses the page." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"New link" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        SGWebPlayerNewLink();
        [SGWebPlayerEngine.shared sendSettings];
    }]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static NSString *SGWebPlayerShortLink(void) {
    NSString *link = SGWebPlayerLink();
    NSRange hash = [link rangeOfString:@"#"];
    NSString *identifier = hash.location == NSNotFound ? link : [link substringFromIndex:hash.location + 1];
    return [NSString stringWithFormat:@"%@/live#%@", SGWebPlayerHost(), identifier];
}

#pragma mark The page

@interface SGWebPlayerPage : SGModPage
@end

@implementation SGWebPlayerPage {
    SGWebPlayerPreview *_preview;
    SGWebPlayerLinkCard *_card;
    UIView *_header;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _preview = [[SGWebPlayerPreview alloc] initWithFrame:CGRectMake(0, 0, 260, 400)];
    _preview.layout = SGWebPlayerLayout();
    _preview.lyricsSize = SGWebPlayerLyricsSize();
    _card = [[SGWebPlayerLinkCard alloc] initWithFrame:CGRectMake(0, 0, 320, 120)];
    [_card grow];
    _header = [UIView new];
    [_header addSubview:_preview];
    [_header addSubview:_card];
    self.tableView.tableHeaderView = _header;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:)
        name:SGWebPlayerDidChangeNotification object:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)changed:(NSNotification *)note {
    [_card refresh];
    [_preview readSoon];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.tableView.bounds.size.width;
    if (width < 1) return;
    CGFloat cardWidth = width - SGRSideMargin * 2;
    CGFloat phoneWidth = MIN(240, width - 80);
    CGFloat phoneHeight = phoneWidth * 1.42;
    _preview.frame = CGRectMake((width - phoneWidth) / 2, 16, phoneWidth, phoneHeight);
    _card.frame = CGRectMake(SGRSideMargin, CGRectGetMaxY(_preview.frame) + 20, cardWidth, 152);
    CGFloat height = CGRectGetMaxY(_card.frame) + 16;
    if (fabs(_header.frame.size.height - height) < 0.5 && _header.frame.size.width == width) return;
    _header.frame = CGRectMake(0, 0, width, height);
    self.tableView.tableHeaderView = _header;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [_card refresh];
    [_preview readSoon];
}

@end

UIViewController *SGWebPlayerSettingsPage(void) {
    SGModRow *master = SGOptionRow(@"Web Player", @"What's playing, in any browser you share the link with", SGKeyWebPlayer);
    master.changed = ^(BOOL on) { on ? SGWebPlayerStart() : SGWebPlayerStop(); };

    SGModSection *link = SGSection(@"Link", @[
        SGStatActionRow(@"Link", @"Scan the code on a computer", ^NSString *{ return SGWebPlayerShortLink(); }, ^{ SGWebPlayerShowCode(); }),
        SGWithSymbol(SGActionRow(@"Copy link", nil, ^{ SGWebPlayerCopyLink(); }), @"doc.on.doc"),
        SGWithSymbol(SGActionRow(@"Share link", nil, ^{ SGWebPlayerShareLink(); }), @"square.and.arrow.up"),
        SGWithSymbol(SGActionRow(@"New link", @"Everyone watching now loses the page", ^{ SGWebPlayerAskNewLink(); }), @"arrow.triangle.2.circlepath"),
    ]);

    SGModRow *shader = SGStatActionRow(@"Background shader", @"Same as the Visualizer", ^NSString *{
        NSString *identifier = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyWebPlayerShader];
        return identifier.length ? identifier : @"Visualizer's";
    }, ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Background shader"
            message:@"Pick the shader in the Visualizer page; the Web Player uses the one chosen there unless this row is given its own."
            preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
        [SGTopController() presentViewController:alert animated:YES completion:nil];
    });

    SGModSection *page = SGSection(@"Page", @[
        SGChoiceRow(@"Layout", @"What the page puts beside the lyrics", SGKeyWebPlayerLayout,
                    @[@"Artwork", @"Lyrics", @"Side by side"], 0),
        SGChoiceRow(@"Lyrics text size", nil, SGKeyWebPlayerLyricsSize,
                    @[@"Small", @"Medium", @"Large"], 1),
        SGSwitchRow(@"Up Next", @"The tracks to come under the lyrics", SGKeyWebPlayerUpNext),
        SGChoiceRow(@"Background", @"Behind the page", SGKeyWebPlayerBackground,
                    @[@"Artwork", @"Visualizer"], 0),
        shader,
    ]);

    SGModSection *playback = SGSection(@"Playback", @[
        SGSwitchRow(@"Shuffle", @"Shuffle what the page plays", SGKeyWebPlayerShuffle),
        SGChoiceRow(@"Shuffle from", @"Where a shuffle starts", SGKeyWebPlayerShuffleFrom,
                    @[@"Off", @"Spotify player", @"Web player"], 0),
    ]);

    SGModSection *access = SGSection(@"Who can watch", @[
        SGChoiceRow(@"Who can open", nil, SGKeyWebPlayerAccess,
                    @[@"Anyone with the link", @"Only me", @"Nobody"], 0),
        SGChoiceRow(@"Who can control", @"Play, pause and skip from the page", SGKeyWebPlayerControl,
                    @[@"Anyone with the link", @"Only me", @"Nobody"], 0),
    ]);

    return [[SGWebPlayerPage alloc] initWithTitle:@"Web Player"
        intro:@"Share what's playing with its lyrics and artwork, or let the page control it. Settings apply at once."
        sections:@[
            SGSection(nil, @[master]),
            link, page, playback, access,
        ]
        footer:@"The page opens at chroma.pw/live. The engine bundle that draws it is not part of this build: without one in Documents/spoti.pw/WebPlayer, the built-in page shows the state the phone sends."];
}

SGModRow *SGWebPlayerSettingsRow(void) {
    SGModRow *row = SGPageRow(@"Web Player", ^UIViewController *{ return SGWebPlayerSettingsPage(); });
    row.value = ^NSString *{ return SGWebPlayerRunning() ? @"On" : @"Off"; };
    return SGWithSymbol(row, @"globe");
}
