#import "SGStatsChartPageController.h"
#import "SGStatsStore.h"
#import "SGStatsChart.h"
#import "SGStatsItem.h"
#import "SGStatsModels.h"
#import "SGStatsCells.h"
#import "SGStatsViews.h"
#import "Settings/SGPageStyle.h"

static NSString *groupName(SGStatsGroup group) {
    switch (group) {
        case SGStatsGroupArtists: return @"Artists";
        case SGStatsGroupAlbums: return @"Albums";
        default: return @"Songs";
    }
}

@interface SGStatsChartPageController ()
@property (nonatomic) SGStatsGroup group;
@property (nonatomic) SGStatsSpan span;
@property (nonatomic, strong) SGStatsChart *chart;
@end

@implementation SGStatsChartPageController

- (instancetype)initWithGroup:(SGStatsGroup)group span:(SGStatsSpan)span {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) {
        _group = group;
        _span = span;
        _chart = [SGStatsStore.shared chartForGroup:group span:span];
        self.title = groupName(group);
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    [self.tableView registerClass:SGStatsChartTitleCell.class forCellReuseIdentifier:@"title"];
    [self.tableView registerClass:SGStatsChartCell.class forCellReuseIdentifier:@"chart"];
    [self.tableView registerClass:SGStatsRankCell.class forCellReuseIdentifier:@"rank"];
    [self.tableView registerClass:SGStatsChartNoteCell.class forCellReuseIdentifier:@"note"];
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? 2 : MAX(1, (NSInteger)self.chart.items.count);
}

- (CGFloat)tableView:(UITableView *)tableView heightForRowAtIndexPath:(NSIndexPath *)indexPath {
    if (indexPath.section == 0) return indexPath.row == 0 ? [SGStatsChartTitleCell height] : [SGStatsChartCell height];
    return [SGStatsRankCell heightWithRun:NO];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    SGStatsChart *chart = self.chart;
    if (indexPath.section == 0 && indexPath.row == 0) {
        SGStatsChartTitleCell *cell = [tableView dequeueReusableCellWithIdentifier:@"title" forIndexPath:indexPath];
        cell.title.text = groupName(self.group);
        cell.caption.text = [NSString stringWithFormat:@"%lld %@ played", chart.count, groupName(self.group).lowercaseString];
        return cell;
    }
    if (indexPath.section == 0) {
        SGStatsChartCell *cell = [tableView dequeueReusableCellWithIdentifier:@"chart" forIndexPath:indexPath];
        NSMutableArray<SGStatsBucket *> *buckets = [NSMutableArray array];
        for (SGStatsItem *item in chart.items) {
            SGStatsBucket *bucket = [SGStatsBucket new];
            bucket.ms = item.ms;
            bucket.name = item.title;
            [buckets addObject:bucket];
        }
        cell.bars.buckets = buckets;
        cell.bars.picked = ^(NSInteger index) {
            if (index >= 0 && index < (NSInteger)chart.items.count) {
                [tableView selectRowAtIndexPath:[NSIndexPath indexPathForRow:index inSection:1] animated:YES scrollPosition:UITableViewScrollPositionMiddle];
            }
        };
        cell.left.text = @"Time in each";
        cell.right.text = chart.compared ? [NSString stringWithFormat:@"%lld before", chart.previousCount] : nil;
        return cell;
    }
    if (!chart.items.count) {
        SGStatsChartNoteCell *cell = [tableView dequeueReusableCellWithIdentifier:@"note" forIndexPath:indexPath];
        cell.note = @"Nothing played in this period yet.";
        return cell;
    }
    SGStatsRankCell *cell = [tableView dequeueReusableCellWithIdentifier:@"rank" forIndexPath:indexPath];
    SGStatsItem *item = chart.items[(NSUInteger)indexPath.row];
    [cell showItem:item place:indexPath.row + 1 compared:chart.compared round:YES run:nil last:indexPath.row == (NSInteger)chart.items.count - 1];
    return cell;
}

- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"In order" : nil;
}

- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    return section == 1 && self.chart.items.count >= 50 ? @"The arrows compare with the chart the period before; NEW wasn't in its top 50." : nil;
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

@end
