#import "SGStatsRangeController.h"
#import "Stats.h"
#import "SGStatsStore.h"
#import "Settings/SGPageStyle.h"

@interface SGStatsRangeController ()
@property (nonatomic) int64_t from;
@property (nonatomic) int64_t to;
@property (nonatomic) SGStatsRange current;
@property (nonatomic, strong) UIColor *field;
@property (nonatomic, strong) UISegmentedControl *segments;
@property (nonatomic, strong) UIDatePicker *startPicker;
@property (nonatomic, strong) UIDatePicker *endPicker;
@property (nonatomic, strong) UILabel *hint;
@end

@implementation SGStatsRangeController

- (instancetype)initFrom:(int64_t)from to:(int64_t)to field:(UIColor *)field {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _from = from;
        _to = to;
        _field = field ?: SGGreen();
        _current = SGStatsRangeWeek;
    }
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.title = @"Date range";
    self.view.backgroundColor = SGPageBackground();
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Cancel" style:UIBarButtonItemStylePlain target:self action:@selector(close)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Done" style:UIBarButtonItemStyleDone target:self action:@selector(done)];
    self.navigationController.navigationBar.tintColor = self.field;

    self.segments = [[UISegmentedControl alloc] initWithItems:@[ @"Week", @"Month", @"Year", @"All" ]];
    self.segments.selectedSegmentIndex = self.current;
    self.segments.selectedSegmentTintColor = self.field;
    [self.segments addTarget:self action:@selector(segmentChanged) forControlEvents:UIControlEventValueChanged];

    self.startPicker = [self picker];
    self.endPicker = [self picker];
    self.startPicker.date = [NSDate dateWithTimeIntervalSince1970:self.from];
    self.endPicker.date = [NSDate dateWithTimeIntervalSince1970:MAX(self.to, self.from + 1)];

    self.hint = [[UILabel alloc] init];
    self.hint.font = SGSubtitleFont();
    self.hint.textColor = SGGrey();
    self.hint.numberOfLines = 0;
    self.hint.text = @"A start and an end day.";

    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[ self.segments, self.startPicker, self.endPicker, self.hint ]];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 16;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:20],
        [stack.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-20],
    ]];
}

- (UIDatePicker *)picker {
    UIDatePicker *picker = [[UIDatePicker alloc] init];
    picker.datePickerMode = UIDatePickerModeDate;
    picker.preferredDatePickerStyle = UIDatePickerStyleInline;
    picker.tintColor = self.field;
    picker.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    return picker;
}

- (void)segmentChanged {
    self.current = (SGStatsRange)self.segments.selectedSegmentIndex;
    BOOL all = self.current == SGStatsRangeAll;
    self.startPicker.hidden = all;
    self.endPicker.hidden = all;
    self.hint.text = all ? @"Everything kept on this iPhone." : @"A start and an end day.";
    if (all) return;
    SGStatsSpan span = SGStatsSpanForRange(self.current, NSDate.date, [SGStatsStore.shared firstPlay]);
    self.startPicker.date = [NSDate dateWithTimeIntervalSince1970:span.start];
    self.endPicker.date = [NSDate dateWithTimeIntervalSince1970:span.end - 1];
}

- (void)close {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)done {
    int64_t from, to;
    if (self.current == SGStatsRangeAll) {
        from = [SGStatsStore.shared firstPlay];
        to = (int64_t)NSDate.date.timeIntervalSince1970;
    } else {
        NSCalendar *calendar = [NSCalendar calendarWithIdentifier:NSCalendarIdentifierGregorian];
        from = (int64_t)[calendar startOfDayForDate:self.startPicker.date].timeIntervalSince1970;
        NSDate *end = [calendar startOfDayForDate:self.endPicker.date];
        to = (int64_t)[[calendar dateByAddingUnit:NSCalendarUnitDay value:1 toDate:end options:0] timeIntervalSince1970];
        if (to <= from) to = from + 86400;
    }
    if (self.picked) self.picked(from, to);
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end
