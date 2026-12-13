#import "SGRecapStoryController.h"
#import "SGRecap.h"
#import "SGRecapPeriod.h"
#import "SGRecapCard.h"
#import "SGRecapMotion.h"
#import "SGRecapClock.h"
#import "SGRecapColumns.h"
#import "SGRecapCounter.h"
#import "SGRecapCover.h"
#import "SGRecapPosterView.h"
#import "SGStatsItem.h"
#import "Stats.h"
#import <QuartzCore/QuartzCore.h>

static UIColor *blend(UIColor *color, UIColor *other, CGFloat share) {
    CGFloat r1, g1, b1, a1, r2, g2, b2, a2;
    [color getRed:&r1 green:&g1 blue:&b1 alpha:&a1];
    [other getRed:&r2 green:&g2 blue:&b2 alpha:&a2];
    return [UIColor colorWithRed:r1 + (r2 - r1) * share green:g1 + (g2 - g1) * share blue:b1 + (b2 - b1) * share alpha:1];
}

static UILabel *makeLabel(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    label.textAlignment = NSTextAlignmentCenter;
    return label;
}

@interface SGRecapStoryController ()
@property (nonatomic, strong) SGRecap *recap;
@property (nonatomic) NSInteger seed;
@property (nonatomic, strong) NSMutableArray<SGRecapCard *> *cards;
@property (nonatomic) NSInteger index;
@property (nonatomic, strong) UIStackView *progress;
@property (nonatomic, strong) UIView *host;
@property (nonatomic, strong) UIButton *share;
@property (nonatomic, strong) NSTimer *ticker;
@property (nonatomic) NSTimeInterval shownAt;
@property (nonatomic) NSTimeInterval pausedAt;
@property (nonatomic) BOOL paused;
@end

@implementation SGRecapStoryController

- (instancetype)initWithRecap:(SGRecap *)recap seed:(NSInteger)seed {
    if ((self = [super initWithNibName:nil bundle:nil])) {
        _recap = recap;
        _seed = seed;
        _cards = [NSMutableArray array];
        _index = 0;
    }
    return self;
}

- (BOOL)prefersStatusBarHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = UIColor.blackColor;

    self.progress = [[UIStackView alloc] init];
    self.progress.axis = UILayoutConstraintAxisHorizontal;
    self.progress.spacing = 4;
    self.progress.distribution = UIStackViewDistributionFillEqually;
    self.progress.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.progress];

    UIButton *close = [UIButton buttonWithType:UIButtonTypeSystem];
    [close setImage:[UIImage systemImageNamed:@"xmark"] forState:UIControlStateNormal];
    close.tintColor = [UIColor colorWithWhite:1 alpha:0.8];
    close.translatesAutoresizingMaskIntoConstraints = NO;
    [close addTarget:self action:@selector(closeTapped) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:close];

    self.share = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.share setImage:[UIImage systemImageNamed:@"square.and.arrow.up"] forState:UIControlStateNormal];
    self.share.tintColor = [UIColor colorWithWhite:1 alpha:0.8];
    self.share.translatesAutoresizingMaskIntoConstraints = NO;
    [self.share addTarget:self action:@selector(shareFrom:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.share];

    self.host = [UIView new];
    self.host.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:self.host];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [self.progress.topAnchor constraintEqualToAnchor:safe.topAnchor constant:10],
        [self.progress.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [self.progress.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [self.progress.heightAnchor constraintEqualToConstant:3],
        [close.topAnchor constraintEqualToAnchor:self.progress.bottomAnchor constant:12],
        [close.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [close.widthAnchor constraintEqualToConstant:32],
        [close.heightAnchor constraintEqualToConstant:32],
        [self.share.centerYAnchor constraintEqualToAnchor:close.centerYAnchor],
        [self.share.trailingAnchor constraintEqualToAnchor:close.leadingAnchor constant:-12],
        [self.share.widthAnchor constraintEqualToConstant:32],
        [self.share.heightAnchor constraintEqualToConstant:32],
        [self.host.topAnchor constraintEqualToAnchor:close.bottomAnchor constant:8],
        [self.host.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor],
        [self.host.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor],
        [self.host.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor],
    ]];

    [self.view addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(held:)];
    [self.view addGestureRecognizer:hold];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    [self.view addGestureRecognizer:pan];

    [self buildCards];
    [self show:0];

    __weak SGRecapStoryController *weak = self;
    self.ticker = [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *timer) {
        [weak tick:timer];
    }];
}

- (UIEdgeInsets)cardInsets {
    return UIEdgeInsetsMake(24, 24, 24, 24);
}

- (UIColor *)tint:(NSInteger)index with:(CGFloat)share {
    static NSArray<UIColor *> *palette;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        palette = @[ [UIColor colorWithRed:0.30 green:0.20 blue:0.55 alpha:1],
                     [UIColor colorWithRed:0.10 green:0.32 blue:0.45 alpha:1],
                     [UIColor colorWithRed:0.45 green:0.16 blue:0.26 alpha:1],
                     [UIColor colorWithRed:0.18 green:0.34 blue:0.20 alpha:1],
                     [UIColor colorWithRed:0.40 green:0.26 blue:0.10 alpha:1] ];
    });
    UIColor *base = palette[(NSUInteger)((index + self.seed) % (NSInteger)palette.count)];
    return blend(base, UIColor.blackColor, share);
}

- (UIView *)stacked:(NSArray<UIView *> *)views {
    UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:views];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.alignment = UIStackViewAlignmentCenter;
    stack.spacing = 14;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    UIView *host = [UIView new];
    [host addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.centerYAnchor constraintEqualToAnchor:host.centerYAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:host.leadingAnchor constant:24],
        [stack.trailingAnchor constraintEqualToAnchor:host.trailingAnchor constant:-24],
    ]];
    return host;
}

- (UIView *)sized:(UIView *)view side:(CGFloat)side {
    view.translatesAutoresizingMaskIntoConstraints = NO;
    CGFloat width = side > 0 ? side : 260;
    CGFloat height = side > 0 ? side : 462;
    [view.widthAnchor constraintEqualToConstant:width].active = YES;
    [view.heightAnchor constraintEqualToConstant:height].active = YES;
    return view;
}

- (UIView *)cardAt:(NSInteger)index {
    SGRecap *recap = self.recap;
    UIColor *soft = [UIColor colorWithWhite:1 alpha:0.6];
    UIFont *kicker = [UIFont systemFontOfSize:13 weight:UIFontWeightHeavy];
    UIFont *big = [UIFont systemFontOfSize:34 weight:UIFontWeightBlack];
    UIFont *huge = [UIFont systemFontOfSize:52 weight:UIFontWeightBlack];
    UIFont *detail = [UIFont systemFontOfSize:16 weight:UIFontWeightMedium];

    switch (index) {
        case 0: {
            UILabel *time = makeLabel(SGStatsDurationText(recap.ms, NO), huge, UIColor.whiteColor);
            return [self stacked:@[ makeLabel(recap.period.name ?: @"Your recap", kicker, soft), time,
                                    makeLabel([NSString stringWithFormat:@"%lld plays · %lld songs · %lld artists", recap.plays, recap.trackCount, recap.artistCount], detail, soft) ]];
        }
        case 1: {
            SGStatsItem *item = recap.tracks.firstObject ?: [SGStatsItem new];
            SGRecapCover *cover = [[SGRecapCover alloc] initWithItem:item side:180];
            cover.round = YES;
            return [self stacked:@[ makeLabel(@"ON REPEAT", kicker, soft), [self sized:cover side:180],
                                    makeLabel(item.title ?: @"", big, UIColor.whiteColor),
                                    makeLabel([NSString stringWithFormat:@"%lld plays", item.plays], detail, soft) ]];
        }
        case 2: {
            SGStatsItem *item = recap.artists.firstObject ?: [SGStatsItem new];
            return [self stacked:@[ makeLabel(@"TOP ARTIST", kicker, soft), makeLabel(item.title ?: @"", huge, UIColor.whiteColor),
                                    makeLabel([NSString stringWithFormat:@"%lld plays", item.plays], detail, soft),
                                    makeLabel([NSString stringWithFormat:@"%.0f%% of your listening", recap.artistShare * 100], detail, soft) ]];
        }
        case 3: {
            SGStatsItem *item = recap.albums.firstObject ?: [SGStatsItem new];
            return [self stacked:@[ makeLabel(@"TOP ALBUM", kicker, soft), makeLabel(item.title ?: @"", big, UIColor.whiteColor),
                                    makeLabel(item.subtitle ?: @"", detail, soft) ]];
        }
        case 4: {
            SGRecapClock *clock = [[SGRecapClock alloc] initWithFrame:CGRectMake(0, 0, 220, 220)];
            clock.hours = recap.hours;
            clock.accent = UIColor.whiteColor;
            [clock sweepAfter:0.3];
            NSString *peak = @"";
            if (clock.peak >= 0) peak = [NSString stringWithFormat:@"Most around %ld:00", (long)clock.peak];
            return [self stacked:@[ makeLabel(@"WHEN YOU LISTEN", kicker, soft), [self sized:clock side:220],
                                    makeLabel(peak, big, UIColor.whiteColor) ]];
        }
        case 5: {
            SGRecapColumns *columns = [[SGRecapColumns alloc] initWithFrame:CGRectMake(0, 0, 280, 160)];
            columns.labels = @[ @"Mon", @"Tue", @"Wed", @"Thu", @"Fri", @"Sat", @"Sun" ];
            columns.values = recap.weekdays;
            columns.accent = UIColor.whiteColor;
            [columns build];
            [columns growAfter:0.3];
            return [self stacked:@[ makeLabel(@"THE WEEK", kicker, soft), [self sized:columns side:160],
                                    makeLabel(@"Your days, Monday first", detail, soft) ]];
        }
        case 6: {
            SGRecapColumns *columns = [[SGRecapColumns alloc] initWithFrame:CGRectMake(0, 0, 320, 160)];
            columns.labels = @[ @"J", @"F", @"M", @"A", @"M", @"J", @"J", @"A", @"S", @"O", @"N", @"D" ];
            columns.values = recap.monthly;
            columns.accent = UIColor.whiteColor;
            [columns build];
            [columns growAfter:0.3];
            return [self stacked:@[ makeLabel(@"THE YEAR", kicker, soft), [self sized:columns side:160],
                                    makeLabel(@"A month at a time", detail, soft) ]];
        }
        case 7: {
            return [self stacked:@[ makeLabel(@"THE RUNS", kicker, soft),
                                    makeLabel([NSString stringWithFormat:@"%lld days", recap.bestStreak], huge, UIColor.whiteColor),
                                    makeLabel(@"in a row, your best streak", detail, soft),
                                    makeLabel(SGStatsDurationText(recap.sessionMs, NO), big, UIColor.whiteColor),
                                    makeLabel(@"in one sitting", detail, soft) ]];
        }
        default: {
            SGRecapPosterView *poster = [[SGRecapPosterView alloc] initWithFrame:CGRectMake(0, 0, 260, 462)];
            poster.recap = recap;
            UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
            [button setTitle:@"Share your recap" forState:UIControlStateNormal];
            button.titleLabel.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
            button.tintColor = UIColor.whiteColor;
            [button addTarget:self action:@selector(shareFrom:) forControlEvents:UIControlEventTouchUpInside];
            return [self stacked:@[ makeLabel(@"THAT WAS IT", kicker, soft), [self sized:poster side:0], button ]];
        }
    }
}

- (void)buildCards {
    NSInteger count = 9;
    for (NSInteger i = 0; i < count; i++) {
        UIView *view = [self cardAt:i];
        NSArray<UIColor *> *tints = @[ [self tint:i with:0], [self tint:i with:0.4] ];
        SGRecapCard *card = [[SGRecapCard alloc] initWithView:view tints:tints];
        card.backdrop = [self tint:i with:0.75];
        card.duration = i == 0 ? 4 : 5;
        [self.cards addObject:card];

        UIView *bar = [UIView new];
        bar.layer.cornerRadius = 1.5;
        bar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
        [self.progress addArrangedSubview:bar];
    }
}

- (void)showProgress:(NSInteger)index {
    for (NSInteger i = 0; i < (NSInteger)self.progress.arrangedSubviews.count; i++) {
        UIView *bar = self.progress.arrangedSubviews[(NSUInteger)i];
        bar.backgroundColor = i < index ? [UIColor colorWithWhite:1 alpha:0.9]
                            : i == index ? [UIColor colorWithWhite:1 alpha:0.5]
                            : [UIColor colorWithWhite:1 alpha:0.2];
    }
}

- (void)show:(NSInteger)index {
    if (index >= (NSInteger)self.cards.count) {
        [self setPaused:YES];
        return;
    }
    self.index = index;
    [self showProgress:index];
    SGRecapCard *card = self.cards[(NSUInteger)index];
    [self.host.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    card.view.frame = self.host.bounds;
    card.view.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [self.host addSubview:card.view];
    self.view.backgroundColor = card.backdrop ?: UIColor.blackColor;
    [card.motion from:card.view delay:0 duration:0.6 damping:0.85 hidden:YES];
    self.shownAt = CACurrentMediaTime();
    self.paused = NO;
}

- (void)showBackdropFor:(SGRecapCard *)card {
    self.view.backgroundColor = card.backdrop ?: UIColor.blackColor;
}

- (void)tick:(NSTimer *)timer {
    if (self.paused) return;
    NSTimeInterval elapsed = CACurrentMediaTime() - self.shownAt;
    NSTimeInterval duration = self.cards[(NSUInteger)self.index].duration;
    UIView *bar = self.progress.arrangedSubviews[(NSUInteger)self.index];
    CGFloat share = MIN(1, elapsed / duration);
    bar.backgroundColor = [UIColor colorWithWhite:1 alpha:0.5 + 0.5 * share];
    if (share >= 1) [self show:self.index + 1];
}

- (void)setPaused:(BOOL)paused {
    if (paused == _paused) return;
    _paused = paused;
    if (paused) {
        self.pausedAt = CACurrentMediaTime();
    } else {
        self.shownAt += CACurrentMediaTime() - self.pausedAt;
    }
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    [self show:self.index + 1];
}

- (void)held:(UILongPressGestureRecognizer *)hold {
    if (hold.state == UIGestureRecognizerStateBegan) [self setPaused:YES];
    else if (hold.state == UIGestureRecognizerStateEnded || hold.state == UIGestureRecognizerStateCancelled || hold.state == UIGestureRecognizerStateFailed) [self setPaused:NO];
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    if ([pan translationInView:self.view].y > 90 && pan.state == UIGestureRecognizerStateEnded) [self closeTapped];
}

- (void)playAgain {
    [self show:0];
}

- (void)shareFrom:(id)sender {
    SGRecapPosterView *poster = [[SGRecapPosterView alloc] initWithFrame:CGRectMake(0, 0, 540, 960)];
    poster.recap = self.recap;
    UIImage *image = [poster image];
    if (!image) return;
    UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[ image ] applicationActivities:nil];
    share.popoverPresentationController.sourceView = self.share;
    [self presentViewController:share animated:YES completion:nil];
}

- (void)coversChanged {
    [self.view setNeedsLayout];
}

- (void)backgrounded {
    [self setPaused:YES];
}

- (void)closeTapped {
    [self.ticker invalidate];
    self.ticker = nil;
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (BOOL)accessibilityPerformEscape {
    [self closeTapped];
    return YES;
}

@end
