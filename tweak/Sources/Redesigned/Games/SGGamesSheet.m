// The Games sheet. See SGGamesSheet.h.
#import "Redesigned/Games/SGGamesSheet.h"
#import "Redesigned/Games/SGGamePane.h"
#import "Redesigned/Games/SGGameKit.h"
#import "Redesigned/Kit/SGRKit.h"

static const CGFloat kRow = 68, kGap = 10;

@interface SGGamesSheet ()
@end

@implementation SGGamesSheet {
    UIView *_source;
    SGGameDeck *_deck;
    UIScrollView *_scroll;
    NSMutableArray<SGGamePress *> *_rows;
    UILabel *_title, *_line;
    UIButton *_close;
}

- (instancetype)initWithSource:(UIView *)source {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _source = source;
    _deck = SGGameDeckFromListPage(SGGameListPageFromObject(source));
    self.modalPresentationStyle = UIModalPresentationOverFullScreen;
    self.modalTransitionStyle = UIModalTransitionStyleCoverVertical;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    _title = [UILabel new];
    _title.text = @"Games";
    _title.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    _title.textColor = SGRPrimary();
    [self.view addSubview:_title];
    _line = [UILabel new];
    _line.numberOfLines = 3;
    _line.font = [UIFont systemFontOfSize:14 weight:UIFontWeightRegular];
    _line.textColor = SGRSecondary();
    _line.text = _deck.songs.count >= 2
        ? [NSString stringWithFormat:@"Six games made from %@'s own songs.", _deck.name ?: @"this playlist"]
        : @"A playlist needs a few songs to play with.";
    [self.view addSubview:_line];
    _close = [UIButton buttonWithType:UIButtonTypeSystem];
    [_close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    _close.tintColor = SGRPrimary();
    _close.accessibilityLabel = @"Close";
    [_close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:_close];
    _scroll = [UIScrollView new];
    _scroll.alwaysBounceVertical = YES;
    [self.view addSubview:_scroll];
    _rows = [NSMutableArray array];
    for (NSInteger kind = 0; kind < SGGameKindCount; kind++) {
        SGGamePress *row = [[SGGamePress alloc] initWithFrame:CGRectZero];
        row.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
        row.layer.cornerRadius = 16;
        row.layer.cornerCurve = kCACornerCurveContinuous;
        row.tag = kind;
        [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
        SGGameArtView *art = [[SGGameArtView alloc] initWithName:SGGameSymbol(kind)];
        art.userInteractionEnabled = NO;
        [row addSubview:art];
        UILabel *name = [UILabel new];
        name.text = SGGameName(kind);
        name.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
        name.textColor = SGRPrimary();
        [row addSubview:name];
        UILabel *line = [UILabel new];
        line.text = SGGameLine(kind);
        line.font = [UIFont systemFontOfSize:13 weight:UIFontWeightRegular];
        line.textColor = SGRSecondary();
        [row addSubview:line];
        UIImageView *chevron = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"chevron.right"]];
        chevron.tintColor = SGRTertiary();
        [row addSubview:chevron];
        row.userInteractionEnabled = _deck.songs.count >= 2;
        row.alpha = row.userInteractionEnabled ? 1 : 0.45;
        [_scroll addSubview:row];
        [_rows addObject:row];
        // Tags say where the row's pieces are, so layout can find them again.
        art.tag = 1;
        name.tag = 2;
        line.tag = 3;
        chevron.tag = 4;
    }
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UIEdgeInsets safe = self.view.safeAreaInsets;
    CGFloat width = self.view.bounds.size.width;
    _close.frame = CGRectMake(width - safe.right - 52, safe.top + 4, 44, 44);
    _title.frame = CGRectMake(20, safe.top + 8, width - 100, 44);
    _line.frame = CGRectMake(20, safe.top + 54, width - 40, 54);
    _scroll.frame = CGRectMake(0, safe.top + 116, width, self.view.bounds.size.height - safe.top - 116 - safe.bottom);
    CGFloat y = 0;
    for (SGGamePress *row in _rows) {
        row.frame = CGRectMake(20, y, width - 40, kRow);
        [row viewWithTag:1].frame = CGRectMake(16, (kRow - 30) / 2, 30, 30);
        [row viewWithTag:2].frame = CGRectMake(60, 13, width - 160, 22);
        [row viewWithTag:3].frame = CGRectMake(60, 36, width - 160, 18);
        [row viewWithTag:4].frame = CGRectMake(width - 72, (kRow - 20) / 2, 20, 20);
        y += kRow + kGap;
    }
    _scroll.contentSize = CGSizeMake(width, y);
}

- (void)rowTapped:(SGGamePress *)row {
    if (_deck.songs.count < 2) return;
    NSArray<NSString *> *classes = @[@"SGCoverGame", @"SGPuzzleGame", @"SGPairsGame",
                                    @"SGYearsGame", @"SGLyricGame", @"SGSnippetGame"];
    Class paneClass = NSClassFromString(classes[row.tag]);
    if (!paneClass) return;
    SGGamePane *pane = [(SGGamePane *)[paneClass alloc] initWithDeck:_deck source:_source];
    [self presentViewController:pane animated:YES completion:nil];
}

- (void)closeTapped {
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
