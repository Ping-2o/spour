// The bug report pages: what a shook-phone report shows, the note and picture pages it pushes, the
// trimmer for a recording, the sent reports, and the crash question. The data behind them
// (SGBugCapture, SGBugRecording, SGCrashWatcher) is in Shared/Updater/SGBugReport.
#import <AVFoundation/AVFoundation.h>
#import <AVKit/AVKit.h>
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Settings/SGModPage.h"
#import "Shared/Updater/SGUpdater.h"
#import "Shared/Updater/SGBugReport.h"

#pragma mark - small pages

@interface SGBugImagePage : UIViewController
- (instancetype)initWithImage:(UIImage *)image;
@end

@implementation SGBugImagePage {
    UIImage *_image;
    UIImageView *_view;
}
- (instancetype)initWithImage:(UIImage *)image {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _image = image;
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = UIColor.blackColor;
    _view = [[UIImageView alloc] initWithImage:_image];
    _view.contentMode = UIViewContentModeScaleAspectFit;
    [self.view addSubview:_view];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _view.frame = self.view.bounds;
}
@end

@interface SGBugTextPage : UIViewController
- (instancetype)initWithTitle:(NSString *)title note:(NSString *)note text:(NSString *)text;
@end

@implementation SGBugTextPage {
    NSString *_title, *_note, *_text;
    UITextView *_view;
}
- (instancetype)initWithTitle:(NSString *)title note:(NSString *)note text:(NSString *)text {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _title = title; _note = note; _text = text;
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = _title;
    self.view.backgroundColor = SGPageBackground();
    _view = [UITextView new];
    _view.editable = NO;
    _view.backgroundColor = SGCardBackground();
    _view.textColor = UIColor.whiteColor;
    _view.font = [UIFont systemFontOfSize:13];
    _view.text = _note.length ? [NSString stringWithFormat:@"%@\n\n%@", _note, _text] : _text;
    _view.textContainerInset = UIEdgeInsetsMake(12, 12, 12, 12);
    [self.view addSubview:_view];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _view.frame = CGRectInset(self.view.bounds, 12, 12);
}
@end

@interface SGBugReportNavigation : UINavigationController
@end
@implementation SGBugReportNavigation
@end

#pragma mark - recording pill

// The small "● 0:00" pill over the app while a screen recording runs, with a stop button. A
// UIWindow of its own so it stays above whatever page is open. The video itself is ReplayKit's.
@interface SGBugRecordingPill : UIWindow
+ (instancetype)pill;
- (void)showWithSeconds:(double)seconds;
- (void)hide;
@end

@implementation SGBugRecordingPill {
    UILabel *_label;
    UIButton *_stop;
    NSTimer *_timer;
    double _seconds;
    id _stoppedObserver;
}

+ (instancetype)pill {
    static SGBugRecordingPill *pill;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:UIWindowScene.class]) continue;
            pill = [[SGBugRecordingPill alloc] initWithWindowScene:(UIWindowScene *)scene];
            break;
        }
    });
    return pill;
}

- (instancetype)initWithWindowScene:(UIWindowScene *)scene {
    if (!(self = [super initWithWindowScene:scene])) return nil;
    self.windowLevel = UIWindowLevelAlert + 1;
    self.backgroundColor = UIColor.clearColor;
    self.frame = CGRectMake(0, 0, scene.coordinateSpace.bounds.size.width, 56);
    UIViewController *root = [UIViewController new];
    root.view.backgroundColor = UIColor.clearColor;
    UIView *pill = [[UIView alloc] initWithFrame:CGRectMake(0, 8, 128, 34)];
    pill.backgroundColor = [UIColor colorWithWhite:0 alpha:0.72];
    pill.layer.cornerRadius = 17;
    pill.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleRightMargin;
    _label = [[UILabel alloc] initWithFrame:CGRectMake(14, 0, 84, 34)];
    _label.textColor = UIColor.whiteColor;
    _label.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
    _label.text = @"● 0:00";
    [pill addSubview:_label];
    _stop = [UIButton buttonWithType:UIButtonTypeSystem];
    _stop.frame = CGRectMake(94, 0, 28, 34);
    [_stop setImage:[UIImage systemImageNamed:@"stop.fill"] forState:UIControlStateNormal];
    _stop.tintColor = UIColor.whiteColor;
    [_stop addTarget:self action:@selector(stopTapped) forControlEvents:UIControlEventTouchUpInside];
    [pill addSubview:_stop];
    [root.view addSubview:pill];
    self.rootViewController = root;
    self.hidden = YES;
    __weak typeof(self) weakSelf = self;
    _stoppedObserver = [NSNotificationCenter.defaultCenter addObserverForName:SGBugRecordingStopped object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(NSNotification *note) { [weakSelf hide]; }];
    return self;
}

- (void)dealloc {
    if (_stoppedObserver) [NSNotificationCenter.defaultCenter removeObserver:_stoppedObserver];
}

- (void)showWithSeconds:(double)seconds {
    _seconds = seconds;
    self.hidden = NO;
    [self update];
    [_timer invalidate];
    __weak typeof(self) weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *timer) {
        SGBugRecordingPill *strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf->_seconds += 1;
        [strongSelf update];
    }];
}

- (void)update {
    int total = (int)_seconds;
    _label.text = [NSString stringWithFormat:@"● %d:%02d", total / 60, total % 60];
}

- (void)stopTapped {
    [SGBugRecording sg_stop];
    [self hide];
}

- (void)hide {
    [_timer invalidate];
    _timer = nil;
    self.hidden = YES;
}

@end

#pragma mark - trim

@interface SGBugTrimHandle : UIView
@property (nonatomic, copy) void (^step)(NSInteger direction);
@end

@implementation SGBugTrimHandle
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = UIColor.whiteColor;
    self.layer.cornerRadius = 3;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitAdjustable;
    return self;
}
- (void)accessibilityIncrement { if (self.step) self.step(1); }
- (void)accessibilityDecrement { if (self.step) self.step(-1); }
@end

@interface SGBugTrimBar : UIView
@property (nonatomic) double duration, start, end, playhead;
@property (nonatomic, copy) void (^moved)(BOOL ended);
@property (nonatomic, copy) void (^scrubbed)(double time);
- (instancetype)initWithAsset:(AVAsset *)asset duration:(double)duration aspect:(double)aspect;
@end

@implementation SGBugTrimBar {
    AVAssetImageGenerator *_generator;
    UIView *_strip, *_dimStart, *_dimEnd, *_frame, *_playheadLine;
    SGBugTrimHandle *_startHandle, *_endHandle;
    double _filledWidth, _aspect, _grab;
    NSInteger _dragging;
}

- (instancetype)initWithAsset:(AVAsset *)asset duration:(double)duration aspect:(double)aspect {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _duration = duration;
    _aspect = aspect;
    _start = 0;
    _end = duration;
    _generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
    _generator.appliesPreferredTrackTransform = YES;
    _generator.maximumSize = CGSizeMake(120, 80);
    _strip = [UIView new];
    _strip.clipsToBounds = YES;
    [self addSubview:_strip];
    _dimStart = [UIView new];
    _dimStart.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    _dimEnd = [UIView new];
    _dimEnd.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    _frame = [UIView new];
    _frame.layer.borderColor = UIColor.whiteColor.CGColor;
    _frame.layer.borderWidth = 2;
    _playheadLine = [UIView new];
    _playheadLine.backgroundColor = UIColor.whiteColor;
    _startHandle = [SGBugTrimHandle new];
    _endHandle = [SGBugTrimHandle new];
    __weak typeof(self) weakSelf = self;
    _startHandle.step = ^(NSInteger direction) { [weakSelf stepHandle:0 by:direction]; };
    _endHandle.step = ^(NSInteger direction) { [weakSelf stepHandle:1 by:direction]; };
    for (UIView *view in @[_dimStart, _dimEnd, _frame, _playheadLine, _startHandle, _endHandle]) [self addSubview:view];
    UIPanGestureRecognizer *pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panned:)];
    [self addGestureRecognizer:pan];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(tapped:)]];
    return self;
}

- (CGRect)track { return CGRectInset(self.bounds, 12, 8); }
- (double)xOf:(double)time { CGRect track = [self track]; return track.origin.x + (time / MAX(_duration, 0.001)) * track.size.width; }
- (double)timeAt:(double)x { CGRect track = [self track]; return MIN(_duration, MAX(0, (x - track.origin.x) / MAX(track.size.width, 1) * _duration)); }

- (void)layoutSubviews {
    [super layoutSubviews];
    CGRect track = [self track];
    _strip.frame = track;
    _dimStart.frame = CGRectMake(track.origin.x, track.origin.y, [self xOf:_start] - track.origin.x, track.size.height);
    _dimEnd.frame = CGRectMake([self xOf:_end], track.origin.y, CGRectGetMaxX(track) - [self xOf:_end], track.size.height);
    _frame.frame = CGRectMake([self xOf:_start], track.origin.y, [self xOf:_end] - [self xOf:_start], track.size.height);
    _playheadLine.frame = CGRectMake([self xOf:_playhead] - 0.5, track.origin.y, 1, track.size.height);
    _startHandle.frame = CGRectMake([self xOf:_start] - 4, track.origin.y, 8, track.size.height);
    _endHandle.frame = CGRectMake([self xOf:_end] - 4, track.origin.y, 8, track.size.height);
    if (!_strip.subviews.count) [self fillStrip];
}

- (void)fillStrip {
    CGRect track = [self track];
    double step = MAX(0.5, _duration / MAX(1, track.size.width / 40));
    for (double time = 0; time < _duration; time += step) {
        CGImageRef image = [_generator copyCGImageAtTime:CMTimeMakeWithSeconds(time, 600) actualTime:NULL error:NULL];
        if (!image) continue;
        UIImageView *view = [[UIImageView alloc] initWithImage:[UIImage imageWithCGImage:image]];
        view.contentMode = UIViewContentModeScaleAspectFill;
        view.clipsToBounds = YES;
        view.frame = CGRectMake((time / _duration) * track.size.width, 0, MAX(1, (step / _duration) * track.size.width), track.size.height);
        [_strip addSubview:view];
        CGImageRelease(image);
    }
}

- (void)setPlayhead:(double)playhead { _playhead = playhead; [self setNeedsLayout]; }
- (void)setStart:(double)start { _start = MIN(MAX(0, start), _end - 0.1); [self setNeedsLayout]; }
- (void)setEnd:(double)end { _end = MAX(MIN(_duration, end), _start + 0.1); [self setNeedsLayout]; }

- (void)stepHandle:(NSInteger)handle by:(NSInteger)direction {
    double step = MAX(0.1, _duration / 100);
    if (handle == 0) self.start = _start + direction * step;
    else self.end = _end + direction * step;
    if (self.moved) self.moved(YES);
}

- (void)panned:(UIPanGestureRecognizer *)pan {
    CGPoint point = [pan locationInView:self];
    if (pan.state == UIGestureRecognizerStateBegan) {
        double toStart = fabs(point.x - [self xOf:_start]), toEnd = fabs(point.x - [self xOf:_end]);
        _dragging = toStart < toEnd ? 0 : 1;
        _grab = _dragging == 0 ? _start : _end;
    }
    double time = [self timeAt:point.x];
    if (_dragging == 0) self.start = time;
    else self.end = time;
    if (self.moved) self.moved(pan.state == UIGestureRecognizerStateEnded);
}

- (void)tapped:(UITapGestureRecognizer *)tap {    double time = [self timeAt:[tap locationInView:self].x];
    self.playhead = time;
    if (self.scrubbed) self.scrubbed(time);
}

@end

@interface SGBugTrimPage : UIViewController
- (instancetype)initWithRecording:(SGBugRecording *)recording trimmed:(void (^)(SGBugRecording *))trimmed recordAgain:(void (^)(void))recordAgain;
@end

@implementation SGBugTrimPage {
    SGBugRecording *_recording;
    void (^_trimmed)(SGBugRecording *);
    void (^_recordAgain)(void);
    AVPlayerViewController *_playerPage;
    AVPlayer *_player;
    SGBugTrimBar *_bar;
    UILabel *_range;
    id _timeObserver;
    BOOL _trimming;
}

- (instancetype)initWithRecording:(SGBugRecording *)recording trimmed:(void (^)(SGBugRecording *))trimmed recordAgain:(void (^)(void))recordAgain {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    _recording = recording;
    _trimmed = [trimmed copy];
    _recordAgain = [recordAgain copy];
    return self;
}

- (void)dealloc {
    if (_timeObserver && _player) [_player removeTimeObserver:_timeObserver];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Trim recording";
    self.view.backgroundColor = SGPageBackground();
    AVPlayerItem *item = [AVPlayerItem playerItemWithURL:_recording.video];
    _player = [AVPlayer playerWithPlayerItem:item];
    _playerPage = [[AVPlayerViewController alloc] init];
    _playerPage.player = _player;
    [self addChildViewController:_playerPage];
    [self.view addSubview:_playerPage.view];
    [_playerPage didMoveToParentViewController:self];

    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:_recording.video options:nil];
    CGSize size = asset.tracks.firstObject.naturalSize;
    _bar = [[SGBugTrimBar alloc] initWithAsset:asset duration:_recording.seconds aspect:size.width / MAX(size.height, 1)];
    __weak typeof(self) weakPage = self;
    _bar.moved = ^(BOOL ended) { [weakPage updateRange]; };
    _bar.scrubbed = ^(double time) { [weakPage seekTo:time]; };
    [self.view addSubview:_bar];

    _range = [UILabel new];
    _range.textColor = SGGrey();
    _range.font = [UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightMedium];
    [self.view addSubview:_range];

    UIButton *trim = [UIButton buttonWithType:UIButtonTypeSystem];
    [trim setTitle:@"Trim" forState:UIControlStateNormal];
    [trim addTarget:self action:@selector(trim) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:trim];
    trim.tag = 1;
    UIButton *again = [UIButton buttonWithType:UIButtonTypeSystem];
    [again setTitle:@"Record Again" forState:UIControlStateNormal];
    [again addTarget:self action:@selector(recordAgain) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:again];
    again.tag = 2;

    __weak typeof(self) weakSelf = self;
    _timeObserver = [_player addPeriodicTimeObserverForInterval:CMTimeMakeWithSeconds(0.05, 600) queue:dispatch_get_main_queue()
        usingBlock:^(CMTime time) { [weakSelf playedTo:CMTimeGetSeconds(time)]; }];
    [self updateRange];
}

- (BOOL)isTrimmed { return _bar.start > 0.05 || _bar.end < _recording.seconds - 0.05; }

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGRect bounds = self.view.bounds;
    _playerPage.view.frame = CGRectMake(0, 0, bounds.size.width, bounds.size.height * 0.55);
    _bar.frame = CGRectMake(0, CGRectGetMaxY(_playerPage.view.frame) + 24, bounds.size.width, 64);
    _range.frame = CGRectMake(16, CGRectGetMaxY(_bar.frame) + 8, bounds.size.width - 32, 18);
    [self.view viewWithTag:1].frame = CGRectMake(16, CGRectGetMaxY(_range.frame) + 16, (bounds.size.width - 40) / 2, 44);
    [self.view viewWithTag:2].frame = CGRectMake(bounds.size.width / 2 + 4, CGRectGetMaxY(_range.frame) + 16, (bounds.size.width - 40) / 2, 44);
}

- (void)playedTo:(double)time {
    if (_trimming) return;
    if (time >= _bar.end) [_player pause];
    _bar.playhead = time;
    [self updateRange];
}

- (void)seekTo:(double)time {
    [_player seekToTime:CMTimeMakeWithSeconds(time, 600) toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
}

- (void)updateRange {
    _range.text = [NSString stringWithFormat:@"%.1f – %.1f s of %.1f s", _bar.start, _bar.end, _recording.seconds];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [_player pause];
}

- (void)recordAgain {
    if (_recordAgain) _recordAgain();
    [self.navigationController popViewControllerAnimated:YES];
}

- (void)trim {
    if (![self isTrimmed]) { [self.navigationController popViewControllerAnimated:YES]; return; }
    _trimming = YES;
    AVAsset *asset = [AVURLAsset URLAssetWithURL:_recording.video options:nil];
    AVMutableComposition *composition = [AVMutableComposition composition];
    NSError *error = nil;
    CMTimeRange range = CMTimeRangeMake(CMTimeMakeWithSeconds(_bar.start, 600), CMTimeMakeWithSeconds(_bar.end - _bar.start, 600));
    if ([composition insertTimeRange:range ofAsset:asset atTime:kCMTimeZero error:&error]) {
        NSURL *output = [[_recording.video URLByDeletingPathExtension] URLByAppendingPathExtension:@"trimmed.mp4"];
        AVAssetExportSession *export = [[AVAssetExportSession alloc] initWithAsset:composition presetName:AVAssetExportPresetPassthrough];
        export.outputURL = output;
        export.outputFileType = AVFileTypeMPEG4;
        export.timeRange = CMTimeRangeMake(kCMTimeZero, composition.duration);
        [export exportAsynchronouslyWithCompletionHandler:^{
            dispatch_async(dispatch_get_main_queue(), ^{
                self->_trimming = NO;
                if (export.status == AVAssetExportSessionStatusCompleted && self->_trimmed) {
                    SGBugRecording *trimmed = [SGBugRecording recordingWithVideo:output];
                    trimmed.track = self->_recording.track;
                    self->_trimmed(trimmed);
                } else {
                    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"The recording couldn't be trimmed"
                        message:export.error.localizedDescription preferredStyle:UIAlertControllerStyleAlert];
                    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
                    [self presentViewController:alert animated:YES completion:nil];
                }
            });
        }];
    } else {
        _trimming = NO;
    }
}

@end

#pragma mark - report

@interface SGBugReportPage : SGPage <UITextViewDelegate>
- (instancetype)initWithCapture:(SGBugCapture *)capture;
@end

@implementation SGBugReportPage {
    SGBugCapture *_capture;
    NSDictionary *_switches;
    UITextView *_text;
    UILabel *_placeholder;
    SGBugRecording *_recording;
    BOOL _shot, _layout, _settings, _energy, _sendRecording, _sending, _sentBefore;
    BOOL _hasText;
}

- (instancetype)initWithCapture:(SGBugCapture *)capture {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    _capture = capture;
    _shot = capture.screenshot != nil;
    _layout = capture.layout.length > 0;
    _settings = YES;
    _energy = capture.energy != nil;
    _sendRecording = YES;
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Report a problem";
    self.view.backgroundColor = SGPageBackground();
    self.tableView.backgroundColor = SGPageBackground();
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Cancel" style:UIBarButtonItemStylePlain target:self action:@selector(cancel)];
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Send" style:UIBarButtonItemStyleDone target:self action:@selector(send)];
    [self showSend];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    if (!_sentBefore) { _sentBefore = YES; [_text becomeFirstResponder]; }
}

- (void)showSend {
    self.navigationItem.rightBarButtonItem.enabled = [self trimmedText].length > 0 && !_sending;
}

- (NSString *)trimmedText {
    return [_text.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @"";
}

- (void)textViewDidChange:(UITextView *)textView {
    _hasText = textView.text.length > 0;
    _placeholder.hidden = _hasText;
    [self showSend];
}

- (BOOL)textView:(UITextView *)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text { return YES; }

- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 3; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    if (section == 1) return 5;
    if (section == 2) return 3;
    return 0;
}
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section {
    return section == 1 ? @"What goes with it" : section == 2 ? @"Recording" : nil;
}
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section {
    if (section == 0) return @"The steps that lead to the problem help most.";
    if (section == 1) return @"The layout and the recording's log leave out any text on screen. Turn the screenshot or the recording off if it shows something private.";
    return @"Screenshots and recordings are kept for 90 days.";
}

- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    if (section != 0) return nil;
    UIView *host = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, 150)];
    _text = [[UITextView alloc] initWithFrame:CGRectInset(host.bounds, 16, 8)];
    _text.delegate = self;
    _text.backgroundColor = SGCardBackground();
    _text.textColor = UIColor.whiteColor;
    _text.font = [UIFont systemFontOfSize:15];
    _text.layer.cornerRadius = 10;
    _text.textContainerInset = UIEdgeInsetsMake(12, 10, 12, 10);
    [host addSubview:_text];
    _placeholder = [[UILabel alloc] initWithFrame:CGRectMake(22, 16, host.bounds.size.width - 60, 20)];
    _placeholder.text = @"What's wrong?";
    _placeholder.textColor = SGGrey();
    _placeholder.userInteractionEnabled = NO;
    [host addSubview:_placeholder];
    return host;
}
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return section == 0 ? 150 : UITableViewAutomaticDimension; }

- (SGModRow *)toggle:(NSString *)title enabled:(BOOL)enabled action:(SEL)action {
    SGModRow *row = [SGModRow new];
    row.title = title;
    return row;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
    cell.backgroundColor = SGCardBackground();
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.detailTextLabel.textColor = SGGrey();
    if (indexPath.section == 1) {
        NSArray *titles = @[@"Screenshot", @"Screen layout", @"Settings", @"Battery use", @"Send the recording"];
        BOOL *values[] = {&_shot, &_layout, &_settings, &_energy, &_sendRecording};
        cell.textLabel.text = titles[indexPath.row];
        UISwitch *toggle = [UISwitch new];
        toggle.on = *values[indexPath.row];
        toggle.tag = indexPath.row;
        [toggle addTarget:self action:@selector(switched:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if (indexPath.section == 2) {
        NSArray *titles = @[@"Record the problem", @"Trim recording", @"Record Again"];
        cell.textLabel.text = titles[indexPath.row];
        cell.accessoryView = nil;
    }
    return cell;
}

- (void)switched:(UISwitch *)toggle {
    BOOL on = toggle.on;
    switch (toggle.tag) {
        case 0: _shot = on; break;
        case 1: _layout = on; break;
        case 2: _settings = on; break;
        case 3: _energy = on; break;
        default: _sendRecording = on; break;
    }
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section != 2) return;
    if (indexPath.row == 0) [self record];
    else if (indexPath.row == 1) [self trim];
    else [self recordAgain];
}

- (void)record {
    [[SGBugRecordingPill pill] showWithSeconds:0];
}
- (void)recordAgain { _recording = nil; [self record]; }
- (void)trim {
    if (!_recording) { [self alert:@"No recording to trim."]; return; }
    SGBugTrimPage *trim = [[SGBugTrimPage alloc] initWithRecording:_recording
        trimmed:^(SGBugRecording *trimmed) { self->_recording = trimmed; [self.tableView reloadData]; }
        recordAgain:^{ [self recordAgain]; }];
    [self.navigationController pushViewController:trim animated:YES];
}

- (void)cancel {
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)send {
    if (_sending) return;
    [self setSending:YES];
    SGBugReport *report = [SGBugReport new];
    report.note = [self trimmedText];
    report.capture = _capture;
    report.recording = _recording;
    report.sendsRecording = _sendRecording;
    id<SGUpdateService> service = SGUpdateServiceHandler();
    if (![service respondsToSelector:@selector(sendReport:reply:)]) {
        [self setSending:NO];
        [self alert:SGUpdateServiceUnavailableError().localizedDescription];
        return;
    }
    [service sendReport:report.dictionaryRepresentation reply:^(NSDictionary *answer, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setSending:NO];
            if (error) { [self alert:error.localizedDescription]; return; }
            [self sent:answer];
        });
    }];
}

- (void)setSending:(BOOL)sending {
    _sending = sending;
    self.navigationItem.rightBarButtonItem.enabled = !sending && [self trimmedText].length > 0;
    self.navigationItem.rightBarButtonItem.title = sending ? @"Sending…" : @"Send";
}

- (void)sent:(NSDictionary *)answer {
    [self alert:@"Thank you. Your reports, under Privacy & tips, shows where it stands."];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)alert:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:nil message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

@end

#pragma mark - crash

@interface SGCrashAskRow : SGModRow
- (NSString *)subtitle;
@end

@implementation SGCrashAskRow
- (NSString *)subtitle {
    NSString *note = [SGCrashWatcher lastCrashNote];
    return note.length ? note : @"A report about it goes to the service on its own.";
}
@end

@interface SGCrashNoteField : UIView <UITextViewDelegate>
@property (nonatomic, readonly) NSString *text;
@end

@implementation SGCrashNoteField {
    UILabel *_placeholder;
    UITextView *_text;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = SGCardBackground();
    self.layer.cornerRadius = 12;
    _text = [[UITextView alloc] initWithFrame:self.bounds];
    _text.backgroundColor = UIColor.clearColor;
    _text.textColor = UIColor.whiteColor;
    _text.font = [UIFont systemFontOfSize:15];
    _text.delegate = self;
    _text.textContainerInset = UIEdgeInsetsMake(12, 10, 12, 10);
    [self addSubview:_text];
    _placeholder = [UILabel new];
    _placeholder.text = @"What were you doing?";
    _placeholder.textColor = SGGrey();
    [self addSubview:_placeholder];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    _text.frame = self.bounds;
    _placeholder.frame = CGRectMake(16, 12, self.bounds.size.width - 32, 20);
}
- (void)textViewDidChange:(UITextView *)textView { _placeholder.hidden = textView.text.length > 0; }
- (BOOL)textView:(UITextView *)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text { return YES; }
- (NSString *)text { return _text.text; }
@end

#pragma mark - sent

@class SGSentNotePage;

@interface SGSentNotePage : SGPage <UITextViewDelegate>
- (instancetype)initWithReport:(NSString *)report added:(void (^)(NSString *note))added;
@end

@interface SGSentReportPage : SGPage
- (instancetype)initWithEntry:(NSDictionary *)entry;
@end

@implementation SGSentReportPage {
    NSDictionary *_entry;
    UIImage *_shot;
    BOOL _loading, _missing;
}
- (instancetype)initWithEntry:(NSDictionary *)entry {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    _entry = entry;
    return self;
}
- (BOOL)hasShot { return _shot != nil; }
- (BOOL)hasRecording { return _entry[@"recording"] != nil; }
- (NSInteger)attachedCount { return (self.hasShot ? 1 : 0) + (self.hasRecording ? 1 : 0); }
- (BOOL)canAdd { return YES; }
- (BOOL)needsInfo { return [_entry[@"status"] isEqualToString:@"Needs more details"]; }
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Problem report";
    self.view.backgroundColor = SGPageBackground();
    self.tableView.backgroundColor = SGPageBackground();
}
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; }
- (void)loadShot { _loading = YES; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 2; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return section == 0 ? (self.hasShot ? 1 : 0) + (self.hasRecording ? 1 : 0) : 1;
}
- (NSString *)headerFor:(NSInteger)section { return section == 0 ? @"Attached" : @"Details"; }
- (NSString *)footerFor:(NSInteger)section { return section == 0 ? @"Screenshots and recordings are kept for 90 days." : nil; }
- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section { return SGSectionHeader(tableView, [self headerFor:section]); }
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return SGSectionHeaderHeight; }
- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section { return SGSectionFooter(tableView, [self footerFor:section]); }
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section { return SGSectionFooterHeight(tableView, [self footerFor:section]); }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
    cell.backgroundColor = SGCardBackground();
    cell.textLabel.textColor = UIColor.whiteColor;
    if (indexPath.section == 0) cell.textLabel.text = self.hasShot ? @"Screenshot" : @"Recording";
    else cell.textLabel.text = _entry[@"note"] ?: @"Add details";
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    if (indexPath.section == 1) [self addDetails];
}
- (void)addDetails {
    SGSentNotePage *page = [[SGSentNotePage alloc] initWithReport:_entry[@"id"] added:^(NSString *note) {
        NSMutableDictionary *entry = [self->_entry mutableCopy];
        entry[@"note"] = note;
        self->_entry = entry;
        [self.tableView reloadData];
    }];
    [self.navigationController pushViewController:page animated:YES];
}
+ (NSArray *)shots { return @[]; }
@end

@implementation SGSentNotePage {
    NSString *_report;
    void (^_added)(NSString *);
    UITextView *_text;
    UILabel *_placeholder;
    BOOL _sending;
}
- (instancetype)initWithReport:(NSString *)report added:(void (^)(NSString *))added {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    _report = report;
    _added = [added copy];
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Add details";
    self.view.backgroundColor = SGPageBackground();
    self.tableView.backgroundColor = SGPageBackground();
    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Send" style:UIBarButtonItemStyleDone target:self action:@selector(send)];
    [self showSend];
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [_text becomeFirstResponder]; }
- (void)showSend { self.navigationItem.rightBarButtonItem.enabled = [self trimmedText].length > 0 && !_sending; }
- (NSString *)trimmedText { return [_text.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] ?: @""; }
- (void)textViewDidChange:(UITextView *)textView { _placeholder.hidden = textView.text.length > 0; [self showSend]; }
- (BOOL)textView:(UITextView *)textView shouldChangeTextInRange:(NSRange)range replacementText:(NSString *)text { return YES; }
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return 1; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return 0; }
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return 160; }
- (UIView *)tableView:(UITableView *)tableView viewForHeaderInSection:(NSInteger)section {
    UIView *host = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, 160)];
    _text = [[UITextView alloc] initWithFrame:CGRectInset(host.bounds, 16, 8)];
    _text.delegate = self;
    _text.backgroundColor = SGCardBackground();
    _text.textColor = UIColor.whiteColor;
    _text.font = [UIFont systemFontOfSize:15];
    _text.layer.cornerRadius = 10;
    _text.textContainerInset = UIEdgeInsetsMake(12, 10, 12, 10);
    [host addSubview:_text];
    _placeholder = [[UILabel alloc] initWithFrame:CGRectMake(22, 16, host.bounds.size.width - 60, 20)];
    _placeholder.text = @"Steps, what you expected, anything else";
    _placeholder.textColor = SGGrey();
    _placeholder.userInteractionEnabled = NO;
    [host addSubview:_placeholder];
    return host;
}
- (void)cancel { [self.navigationController popViewControllerAnimated:YES]; }
- (void)setSending:(BOOL)sending { _sending = sending; [self showSend]; }
- (void)send {
    if (_sending) return;
    [self setSending:YES];
    id<SGUpdateService> service = SGUpdateServiceHandler();
    if (![service respondsToSelector:@selector(sendReport:reply:)]) {
        [self setSending:NO];
        [self say:SGUpdateServiceUnavailableError().localizedDescription];
        return;
    }
    [service sendReport:@{@"id": _report ?: @"", @"note": [self trimmedText]} reply:^(NSDictionary *answer, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setSending:NO];
            if (error) { [self say:error.localizedDescription]; return; }
            [self sent:answer];
        });
    }];
}
- (void)sent:(NSDictionary *)answer {
    if (_added) _added([self trimmedText]);
    [self.navigationController popViewControllerAnimated:YES];
}
- (void)say:(NSString *)message {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:nil message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
@end

@interface SGSentReportsPage : SGPage
@end

@implementation SGSentReportsPage {
    NSArray<NSDictionary *> *_reports;
    UIView *_empty, *_signedOut;
    id _accountObserver;
    BOOL _asking, _unreachable;
}
- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleInsetGrouped])) return nil;
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Your reports";
    self.view.backgroundColor = SGPageBackground();
    self.tableView.backgroundColor = SGPageBackground();
    _empty = SGNote(@"Problems you report by shaking the phone show up here, with where each one stands.");
    _signedOut = SGNote(@"Reports go with your account. Sign in to see the ones you sent, from any phone.");
}
- (void)dealloc { if (_accountObserver) [NSNotificationCenter.defaultCenter removeObserver:_accountObserver]; }
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; [self ask]; }
- (void)viewWillLayoutSubviews { [super viewWillLayoutSubviews]; }
- (void)viewDidLayoutSubviews { [super viewDidLayoutSubviews]; }
- (BOOL)signedOut { return NO; }
- (void)show { [self.tableView reloadData]; }
- (void)ask {
    if (_asking) return;
    _asking = YES;
    id<SGUpdateService> service = SGUpdateServiceHandler();
    if (![service respondsToSelector:@selector(fetchSentReports:)]) {
        _asking = NO;
        _unreachable = YES;
        [self show];
        return;
    }
    [service fetchSentReports:^(NSArray<NSDictionary *> *reports, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_asking = NO;
            self->_unreachable = error != nil;
            self->_reports = reports ?: @[];
            [self show];
        });
    }];
}
- (UIView *)footer {
    if (_unreachable) return SGNote(@"The service couldn't be reached. Pull down to try again.");
    return SGNote(@"Screenshots and recordings are kept for 90 days.");
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return _reports.count ? 1 : 0; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return _reports.count; }
- (CGFloat)tableView:(UITableView *)tableView heightForHeaderInSection:(NSInteger)section { return 0.001; }
- (UIView *)tableView:(UITableView *)tableView viewForFooterInSection:(NSInteger)section { return [self footer]; }
- (CGFloat)tableView:(UITableView *)tableView heightForFooterInSection:(NSInteger)section {
    UIView *footer = [self footer];
    return footer ? [footer sizeThatFits:CGSizeMake(tableView.bounds.size.width, CGFLOAT_MAX)].height : 0.001;
}
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    NSDictionary *entry = _reports[indexPath.row];
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"cell"];
    if (!cell) cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"cell"];
    cell.backgroundColor = SGCardBackground();
    cell.textLabel.text = entry[@"title"] ?: @"Problem report";
    cell.textLabel.textColor = UIColor.whiteColor;
    cell.detailTextLabel.text = entry[@"status"] ?: @"On the list";
    cell.detailTextLabel.textColor = SGGrey();
    cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    return cell;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    [tableView deselectRowAtIndexPath:indexPath animated:YES];
    [self.navigationController pushViewController:[[SGSentReportPage alloc] initWithEntry:_reports[indexPath.row]] animated:YES];
}
@end

#pragma mark - entry points

@interface SGCrashReportController : UIViewController
@end

@implementation SGCrashReportController {
    UIScrollView *_scroll;
    UILabel *_title, *_note;
    SGCrashNoteField *_field;
    UIButton *_send, *_dont;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = SGPageBackground();
    _scroll = [[UIScrollView alloc] initWithFrame:self.view.bounds];
    [self.view addSubview:_scroll];
    _title = [UILabel new];
    _title.text = @"Spotify closed unexpectedly";
    _title.font = [UIFont systemFontOfSize:26 weight:UIFontWeightBold];
    _title.textColor = UIColor.whiteColor;
    _title.numberOfLines = 0;
    _note = [UILabel new];
    _note.text = @"A report about it goes to the service on its own. What you were doing helps find the cause.";
    _note.font = [UIFont systemFontOfSize:14];
    _note.textColor = SGGrey();
    _note.numberOfLines = 0;
    _field = [[SGCrashNoteField alloc] initWithFrame:CGRectZero];
    _send = [UIButton buttonWithType:UIButtonTypeSystem];
    [_send setTitle:@"Send" forState:UIControlStateNormal];
    [_send addTarget:self action:@selector(send) forControlEvents:UIControlEventTouchUpInside];
    _dont = [UIButton buttonWithType:UIButtonTypeSystem];
    [_dont setTitle:@"Don't ask again" forState:UIControlStateNormal];
    [_dont addTarget:self action:@selector(decline) forControlEvents:UIControlEventTouchUpInside];
    for (UIView *view in @[_title, _note, _field, _send, _dont]) [_scroll addSubview:view];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    _scroll.frame = self.view.bounds;
    CGFloat width = self.view.bounds.size.width - 32, top = 32;
    _title.frame = CGRectMake(16, top, width, 70); top = CGRectGetMaxY(_title.frame) + 10;
    _note.frame = CGRectMake(16, top, width, 50); top = CGRectGetMaxY(_note.frame) + 16;
    _field.frame = CGRectMake(16, top, width, 112); top = CGRectGetMaxY(_field.frame) + 20;
    _send.frame = CGRectMake(16, top, width, 44); top = CGRectGetMaxY(_send.frame) + 8;
    _dont.frame = CGRectMake(16, top, width, 44);
    _scroll.contentSize = CGSizeMake(self.view.bounds.size.width, CGRectGetMaxY(_dont.frame) + 24);
}

- (void)send {
    NSString *note = _field.text.length ? _field.text : @"(no details)";
    id<SGUpdateService> service = SGUpdateServiceHandler();
    if ([service respondsToSelector:@selector(sendReport:reply:)]) {
        [service sendReport:@{@"note": note, @"crash": [SGCrashWatcher lastCrashNote] ?: @""} reply:^(NSDictionary *answer, NSError *error) { }];
    }
    [SGCrashWatcher clearLastCrash];
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)decline {
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:SGKeyCrashDontAsk];
    [SGCrashWatcher clearLastCrash];
    [self dismissViewControllerAnimated:YES completion:nil];
}

@end

UIViewController *SGBugReportPageForShake(void) {
    SGBugReportPage *page = [[SGBugReportPage alloc] initWithCapture:[SGBugCapture capture]];
    return [[SGBugReportNavigation alloc] initWithRootViewController:page];
}

UIViewController *SGSentReportsViewController(void) {
    return [[SGSentReportsPage alloc] init];
}

UIViewController *SGCrashReportPage(void) {
    if ([NSUserDefaults.standardUserDefaults boolForKey:SGKeyCrashDontAsk]) return nil;
    if (![SGCrashWatcher lastCrashNote]) return nil;
    return [[SGBugReportNavigation alloc] initWithRootViewController:[[SGCrashReportController alloc] init]];
}
