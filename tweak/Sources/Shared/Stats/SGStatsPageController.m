#import "SGStatsPageController.h"
#import "SGStatsChartPageController.h"
#import "SGStatsHistoryPage.h"
#import "SGStatsRangeController.h"
#import "SGStatsStore.h"
#import "SGStatsSummary.h"
#import "SGStatsItem.h"
#import "SGStatsPlay.h"
#import "SGStatsCells.h"
#import "SGStatsViews.h"
#import "SGStatsArtwork.h"
#import "SGRecapBuilder.h"
#import "SGRecapPeriod.h"
#import "SGRecapStoryController.h"
#import "Recap.h"
#import "Settings/SGPageStyle.h"
#import <QuartzCore/QuartzCore.h>

static BOOL usesMinutes(void) {
    return [NSUserDefaults.standardUserDefaults boolForKey:SGKeyStatsInMinutes];
}

typedef NS_ENUM(NSInteger, SGStatsRowKind) {
    SGStatsRowHero = 0,
    SGStatsRowFacts,
    SGStatsRowControls,
    SGStatsRowClock,
    SGStatsRowStreaks,
    SGStatsRowShelfTracks,
    SGStatsRowShelfArtists,
    SGStatsRowShelfAlbums,
    SGStatsRowHistory,
    SGStatsRowRecap,
};

@interface SGStatsPageController ()
@property (nonatomic) SGStatsRange range;
@property (nonatomic, strong) NSDate *anchor;
@property (nonatomic) SGStatsSpan span;
@property (nonatomic, strong) SGStatsSummary *summary;
@property (nonatomic, copy) NSArray<NSArray<NSNumber *> *> *parts;
@end

@implementation SGStatsPageController

- (instancetype)init {
    return [self initWithRange:SGStatsRangeWeek anchor:NSDate.date];
}

- (instancetype)initWithRange:(SGStatsRange)range anchor:(NSDate *)anchor {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _range = range;
        _anchor = anchor ?: NSDate.date;
        _parts = @[
            @[ @(SGStatsRowHero), @(SGStatsRowFacts) ],
            @[ @(SGStatsRowControls), @(SGStatsRowClock), @(SGStatsRowStreaks) ],
            @[ @(SGStatsRowShelfTracks) ],
            @[ @(SGStatsRowShelfArtists) ],
            @[ @(SGStatsRowShelfAlbums) ],
            @[ @(SGStatsRowHistory), @(SGStatsRowRecap) ],
        ];
        self.title = @"Listening stats";
        [self readSpan];
        [self readSummary];
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:SGStatsHeroCell.class forCellReuseIdentifier:@"hero"];
    [self.tableView registerClass:SGStatsFactsCell.class forCellReuseIdentifier:@"facts"];
    [self.tableView registerClass:SGStatsControlsCell.class forCellReuseIdentifier:@"controls"];
    [self.tableView registerClass:SGStatsClockCell.class forCellReuseIdentifier:@"clock"];
    [self.tableView registerClass:SGStatsStreaksCell.class forCellReuseIdentifier:@"streaks"];
    [self.tableView registerClass:SGStatsShelfCell.class forCellReuseIdentifier:@"shelf"];
    [self.tableView registerClass:UITableViewCell.class forCellReuseIdentifier:@"link"];
}

- (void)viewWillAppear:(BOOL)animated {
    [self readSpan];
    [self readSummary];
    SGRecapNoteDue();
    [super viewWillAppear:animated];
    [self.tableView reloadData];
}

- (void)readSpan {
    self.span = SGStatsSpanForRange(self.range, self.anchor, [SGStatsStore.shared firstPlay]);
}

- (void)readSummary {
    self.summary = [SGStatsStore.shared summaryFrom:self.span.start to:self.span.end range:self.range];
}

#pragma mark - Table

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView {
    return (NSInteger)self.parts.count;
}

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.parts[(NSUInteger)section].count;
}

- (SGStatsRowKind)kindAt:(NSIndexPath *)path {
    return (SGStatsRowKind)self.parts[(NSUInteger)path.section][(NSUInteger)path.row].integerValue;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    switch (section) {
        case 2: return @"Top songs";
        case 3: return @"Top artists";
        case 4: return @"Top albums";
        default: return nil;
    }
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    CGFloat width = CGRectGetWidth(tableView.bounds);
    switch ([self kindAt:indexPath]) {
        case SGStatsRowHero: return [SGStatsHeroCell coverHeightFor:width] + 28;
        case SGStatsRowFacts: return [SGStatsFactsCell height];
        case SGStatsRowControls: return [SGStatsControlsCell height];
        case SGStatsRowClock: return [SGStatsClockCell height];
        case SGStatsRowStreaks: return [SGStatsStreaksCell height];
        case SGStatsRowShelfTracks:
        case SGStatsRowShelfArtists:
        case SGStatsRowShelfAlbums: return [SGStatsShelfCell heightRound:YES];
        default: return 52;
    }
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SGStatsSummary *summary = self.summary;
    switch ([self kindAt:indexPath]) {
        case SGStatsRowHero: {
            SGStatsHeroCell *cell = [tableView dequeueReusableCellWithIdentifier:@"hero" forIndexPath:indexPath];
            [cell showCover:nil dissolve:nil field:SGGreen() animated:NO];
            [cell showCaption:SGStatsRangeName(self.range)
                        total:SGStatsDurationText(summary.ms, usesMinutes())
                         line:[NSString stringWithFormat:@"%lld plays · %lld songs · %lld artists", summary.plays, (long long)summary.tracks.count, (long long)summary.artists.count]];
            cell.totalTapped = ^{
                NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
                [defaults setBool:![defaults boolForKey:SGKeyStatsInMinutes] forKey:SGKeyStatsInMinutes];
                [self.tableView reloadData];
            };
            SGStatsItem *top = summary.tracks.firstObject;
            if (top.artwork.length) {
                SGStatsCover(top.artwork, ^(UIImage *image) {
                    if (image) [cell showCover:image dissolve:nil field:SGGreen() animated:YES];
                });
            }
            return cell;
        }
        case SGStatsRowFacts: {
            SGStatsFactsCell *cell = [tableView dequeueReusableCellWithIdentifier:@"facts" forIndexPath:indexPath];
            [cell showNumbers:@[ @(summary.plays).stringValue, @(summary.currentStreak).stringValue, @(summary.bestStreak).stringValue, @(summary.days.count).stringValue ]
                     captions:@[ @"plays", @"day streak", @"best", @"active days" ]
                       colors:@[ SGGreen(), UIColor.whiteColor, UIColor.whiteColor, UIColor.whiteColor ]];
            return cell;
        }
        case SGStatsRowControls: {
            SGStatsControlsCell *cell = [tableView dequeueReusableCellWithIdentifier:@"controls" forIndexPath:indexPath];
            SGStatsControls *controls = [SGStatsControls new];
            [controls.segments addTarget:self action:@selector(segmentChanged:) forControlEvents:UIControlEventValueChanged];
            [controls.previous addTarget:self action:@selector(stepBack) forControlEvents:UIControlEventTouchUpInside];
            [controls.next addTarget:self action:@selector(stepForward) forControlEvents:UIControlEventTouchUpInside];
            [controls showRange:self.range == SGStatsRangeWeek ? @"Week" : self.range == SGStatsRangeMonth ? @"Month" : @"Year" field:SGGreen()];
            cell.controls = controls;
            return cell;
        }
        case SGStatsRowClock: {
            SGStatsClockCell *cell = [tableView dequeueReusableCellWithIdentifier:@"clock" forIndexPath:indexPath];
            [cell showHours:summary.hours];
            return cell;
        }
        case SGStatsRowStreaks: {
            SGStatsStreaksCell *cell = [tableView dequeueReusableCellWithIdentifier:@"streaks" forIndexPath:indexPath];
            [cell showCurrent:(NSInteger)summary.currentStreak best:(NSInteger)summary.bestStreak];
            return cell;
        }
        case SGStatsRowShelfTracks:
        case SGStatsRowShelfArtists:
        case SGStatsRowShelfAlbums: {
            SGStatsShelfCell *cell = [tableView dequeueReusableCellWithIdentifier:@"shelf" forIndexPath:indexPath];
            SGStatsGroup group = [self kindAt:indexPath] == SGStatsRowShelfTracks ? SGStatsGroupTracks
                               : [self kindAt:indexPath] == SGStatsRowShelfArtists ? SGStatsGroupArtists : SGStatsGroupAlbums;
            NSArray<SGStatsItem *> *items = group == SGStatsGroupTracks ? summary.tracks : group == SGStatsGroupArtists ? summary.artists : summary.albums;
            [cell showItems:items];
            cell.opened = ^(SGStatsItem *item) { [self openChart:group]; };
            return cell;
        }
        default: {
            UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"link" forIndexPath:indexPath];
            BOOL history = [self kindAt:indexPath] == SGStatsRowHistory;
            cell.textLabel.text = history ? @"Listening history" : @"Play as a recap";
            cell.textLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
            cell.textLabel.textColor = history ? UIColor.whiteColor : SGGreen();
            cell.backgroundColor = SGCardBackground();
            cell.accessoryType = history ? UITableViewCellAccessoryDisclosureIndicator : UITableViewCellAccessoryNone;
            cell.selectionStyle = UITableViewCellSelectionStyleDefault;
            return cell;
        }
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    switch ([self kindAt:indexPath]) {
        case SGStatsRowHistory:
            [self.navigationController pushViewController:[SGStatsHistoryPage new] animated:YES];
            break;
        case SGStatsRowRecap:
            [self playRecap];
            break;
        default:
            break;
    }
}

#pragma mark - Period

- (void)segmentChanged:(UISegmentedControl *)segments {
    self.range = (SGStatsRange)segments.selectedSegmentIndex;
    self.anchor = NSDate.date;
    [self readSpan];
    [self readSummary];
    [self.tableView reloadData];
}

- (void)step:(NSInteger)direction {
    if (self.range == SGStatsRangeAll) return;
    NSDateComponents *step = [NSDateComponents new];
    if (self.range == SGStatsRangeWeek) step.weekOfYear = direction;
    else if (self.range == SGStatsRangeMonth) step.month = direction;
    else step.year = direction;
    NSDate *moved = [[NSCalendar currentCalendar] dateByAddingComponents:step toDate:self.anchor options:0];
    if (!moved) return;
    self.anchor = moved;
    [self readSpan];
    [self readSummary];
    [self.tableView reloadData];
}

- (void)stepBack { [self step:-1]; }
- (void)stepForward { [self step:1]; }

- (void)openChart:(SGStatsGroup)group {
    [self.navigationController pushViewController:[[SGStatsChartPageController alloc] initWithGroup:group span:self.span] animated:YES];
}

- (void)playRecap {
    int64_t zone = [NSTimeZone.localTimeZone secondsFromGMTForDate:NSDate.date];
    int64_t startDay = (self.span.start + zone) / 86400;
    int64_t endDay = (self.span.end + zone) / 86400;
    SGRecapKind kind = self.range == SGStatsRangeMonth ? SGRecapKindMonth : self.range == SGStatsRangeYear || self.range == SGStatsRangeAll ? SGRecapKindYear : SGRecapKindWeek;
    SGRecapPeriod *period = [SGRecapPeriod periodWithKind:kind startDay:startDay endDay:endDay partial:self.span.end > (int64_t)NSDate.date.timeIntervalSince1970];
    SGRecapBuilder *builder = [[SGRecapBuilder alloc] initWithPeriods:@[ period ] firstWeekday:[NSCalendar currentCalendar].firstWeekday];
    for (SGStatsPlay *play in [SGStatsStore.shared playsFrom:self.span.start to:self.span.end]) [builder addPlay:play];
    SGRecapStoryController *story = [[SGRecapStoryController alloc] initWithRecap:[builder recapOf:period] seed:0];
    story.modalPresentationStyle = UIModalPresentationFullScreen;
    [self presentViewController:story animated:YES completion:nil];
}

@end

UIViewController *SGStatsPage(void) {
    return [[SGStatsPageController alloc] init];
}
