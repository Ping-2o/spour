#import <AVFoundation/AVFoundation.h>
#import <MetricKit/MetricKit.h>
#import <sys/utsname.h>
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "SGUpdater.h"
#import "SGBugReport.h"

NSString *const SGBugRecordingStopped = @"spotifyglass.bug.recordingStopped";
NSString *const SGCrashReportedNotification = @"spotifyglass.crash.reported";
NSString *const SGKeyCrashReport = @"spotifyglass.crash.report";
NSString *const SGKeyCrashDontAsk = @"spotifyglass.crash.dontAsk";

static NSString *modelName(void) {
    struct utsname info;
    return uname(&info) == 0 ? @(info.machine) : @"iPhone";
}

@implementation SGBugCapture

+ (UIWindow *)keyWindow {
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        UIWindowScene *windowScene = (UIWindowScene *)scene;
        for (UIWindow *window in windowScene.windows) if (window.isKeyWindow) return window;
        if (windowScene.windows.firstObject) return windowScene.windows.firstObject;
    }
    return nil;
}

+ (instancetype)capture {
    SGBugCapture *capture = [SGBugCapture new];
    UIWindow *window = [self keyWindow];
    if (window) {
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithBounds:window.bounds];
        capture.image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [window drawViewHierarchyInRect:window.bounds afterScreenUpdates:NO];
        }];
        capture.screenshot = capture.image ? UIImagePNGRepresentation(capture.image) : nil;
        capture.layout = [self layoutTextForView:window];
    }
    capture.screen = NSStringFromClass(SGTopController().class);
    capture.state = [[self stateNow] mutableCopy];
    capture.energy = [self energyNow];
    return capture;
}

+ (void)walk:(UIView *)view depth:(NSInteger)depth into:(NSMutableString *)out {
    CGFloat alpha = view.alpha;
    BOOL hidden = view.hidden;
    BOOL offscreen = view.window == nil;
    NSMutableString *flags = [NSMutableString string];
    if (view.isAccessibilityElement) [flags appendString:@" key"];
    if (offscreen) [flags appendString:@" off screen"];
    else if (hidden) [flags appendString:@" hidden"];
    NSString *identifier = view.accessibilityIdentifier;
    if (identifier.length && ![identifier containsString:@" "] && identifier.length < 40) {
        [flags appendFormat:@" id %@", identifier];
    }
    [out appendFormat:@"%@ < %@ %.0f,%.0f %.0fx%.0f alpha %.2f%@\n",
        [@"" stringByPaddingToLength:(NSUInteger)depth * 2 withString:@" " startingAtIndex:0],
        NSStringFromClass(view.class), view.frame.origin.x, view.frame.origin.y,
        view.frame.size.width, view.frame.size.height, alpha, flags];
    // A text is kept as its length: the report leaves out what was on screen.
    if ([view isKindOfClass:UILabel.class] || [view isKindOfClass:UITextView.class] ||
        [view isKindOfClass:UITextField.class]) {
        NSString *text = [view valueForKey:@"text"];
        if ([text isKindOfClass:NSString.class] && text.length) {
            [out appendFormat:@"%@ text·%lu\n",
                [@"" stringByPaddingToLength:(NSUInteger)(depth + 1) * 2 withString:@" " startingAtIndex:0],
                (unsigned long)text.length];
        }
    }
    for (UIView *child in view.subviews) [self walk:child depth:depth + 1 into:out];
}

+ (NSString *)layoutTextForView:(UIView *)view {
    if (!view) return @"";
    NSMutableString *out = [NSMutableString stringWithFormat:@"== screen %.0fx%.0f, %@\n== view controllers\n",
        UIScreen.mainScreen.bounds.size.width, UIScreen.mainScreen.bounds.size.height,
        NSStringFromClass(SGTopController().class)];
    [self walk:view depth:0 into:out];
    return out;
}

static BOOL looksSecret(NSString *key) {
    static NSRegularExpression *pattern;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        pattern = [NSRegularExpression regularExpressionWithPattern:@"token|secret|password|credential|cookie|api[-_.]?key|bearer"
                                                            options:NSRegularExpressionCaseInsensitive error:NULL];
    });
    return [pattern firstMatchInString:key options:0 range:NSMakeRange(0, key.length)] != nil;
}

+ (NSDictionary *)stateNow {
    NSMutableDictionary *state = [NSMutableDictionary dictionary];
    NSDictionary *domain = [NSUserDefaults.standardUserDefaults persistentDomainForName:NSBundle.mainBundle.bundleIdentifier] ?: @{};
    for (NSString *key in domain) {
        if (![key hasPrefix:@"spotifyglass."]) continue;
        id value = domain[key];
        if (looksSecret(key)) { state[key] = @"<redacted>"; continue; }
        if ([value isKindOfClass:NSString.class] && looksSecret(value)) { state[key] = @"<redacted>"; continue; }
        if ([value isKindOfClass:NSData.class] || [value isKindOfClass:NSDate.class]) {
            state[key] = [value description];
        } else if ([NSJSONSerialization isValidJSONObject:@[value]]) {
            state[key] = value;
        } else {
            state[key] = [value description];
        }
    }
    return state;
}

+ (NSDictionary *)energyNow {
    UIDevice *device = UIDevice.currentDevice;
    NSMutableDictionary *energy = [@{
        @"model": modelName(),
        @"ios": device.systemVersion ?: @"",
        @"memory": @(NSProcessInfo.processInfo.physicalMemory),
        @"uptime": @(NSProcessInfo.processInfo.systemUptime),
        @"lowPower": @(NSProcessInfo.processInfo.lowPowerModeEnabled),
    } mutableCopy];
    if (device.batteryLevel >= 0) energy[@"battery"] = @(device.batteryLevel);
    energy[@"charging"] = @(device.batteryState == UIDeviceBatteryStateCharging || device.batteryState == UIDeviceBatteryStateFull);
    return energy;
}

@end

@implementation SGBugRecording

+ (instancetype)recordingWithVideo:(NSURL *)video {
    if (!video) return nil;
    SGBugRecording *recording = [SGBugRecording new];
    recording.video = video;
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:video options:nil];
    recording.seconds = CMTimeGetSeconds(asset.duration);
    AVAssetImageGenerator *generator = [AVAssetImageGenerator assetImageGeneratorWithAsset:asset];
    generator.appliesPreferredTrackTransform = YES;
    CGImageRef image = [generator copyCGImageAtTime:CMTimeMakeWithSeconds(MAX(0, recording.seconds / 2), 600) actualTime:NULL error:NULL];
    if (image) {
        recording.poster = [UIImage imageWithCGImage:image];
        CGImageRelease(image);
    }
    NSURL *log = [video.URLByDeletingPathExtension URLByAppendingPathExtension:@"log"];
    recording.track = [NSData dataWithContentsOfURL:log];
    return recording;
}

+ (void)sg_stop {
    [NSNotificationCenter.defaultCenter postNotificationName:SGBugRecordingStopped object:nil];
}

@end

#pragma mark - crash watcher

@interface SGCrashWatcher () <MXMetricManagerSubscriber>
@property (nonatomic) BOOL started;
@end

@implementation SGCrashWatcher

+ (instancetype)shared {
    static SGCrashWatcher *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGCrashWatcher new]; });
    return shared;
}

+ (void)start {
    if (@available(iOS 14.0, *)) {
        SGCrashWatcher *watcher = self.shared;
        if (watcher.started) return;
        watcher.started = YES;
        [[MXMetricManager sharedManager] addSubscriber:watcher];
    }
}

- (void)didReceiveDiagnosticPayloads:(NSArray<MXDiagnosticPayload *> *)payloads {
    if (@available(iOS 14.0, *)) {
        NSMutableArray<NSString *> *notes = [NSMutableArray array];
        for (MXDiagnosticPayload *payload in payloads) {
            for (MXCrashDiagnostic *crash in payload.crashDiagnostics) {
                [notes addObject:[NSString stringWithFormat:@"%@ · signal %@ · %@",
                    crash.exceptionType ?: @"crash", crash.signal ?: @"?", crash.terminationReason ?: @""]];
            }
            for (MXHangDiagnostic *hang in payload.hangDiagnostics) {
                [notes addObject:[NSString stringWithFormat:@"hang · %.1f s", hang.hangDuration.doubleValue]];
            }
        }
        if (!notes.count) return;
        NSDictionary *report = @{@"note": [notes componentsJoinedByString:@"\n"], @"at": NSDate.date};
        [NSUserDefaults.standardUserDefaults setObject:report forKey:SGKeyCrashReport];
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter postNotificationName:SGCrashReportedNotification object:nil];
        });
    }
}

+ (NSString *)lastCrashNote {
    NSDictionary *report = [NSUserDefaults.standardUserDefaults dictionaryForKey:SGKeyCrashReport];
    return [report[@"note"] isKindOfClass:NSString.class] ? report[@"note"] : nil;
}

+ (void)clearLastCrash {
    [NSUserDefaults.standardUserDefaults removeObjectForKey:SGKeyCrashReport];
}

@end

#pragma mark - the report

@implementation SGBugReport

- (NSInteger)attachedCount {
    NSInteger count = 0;
    if (self.capture) count++;
    if (self.recording && self.sendsRecording) count++;
    return count;
}

- (NSDictionary *)dictionaryRepresentation {
    NSMutableDictionary *report = [NSMutableDictionary dictionary];
    report[@"note"] = self.note ?: @"";
    report[@"version"] = @(SG_VERSION);
    report[@"device"] = modelName();
    report[@"ios"] = UIDevice.currentDevice.systemVersion ?: @"";
    report[@"spotify"] = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    report[@"screen"] = self.capture.screen ?: @"";
    report[@"layout"] = self.capture.layout ?: @"";
    report[@"state"] = self.capture.state ?: @{};
    report[@"energy"] = self.capture.energy ?: @{};
    report[@"hasScreenshot"] = @(self.capture.screenshot != nil);
    report[@"recordingSeconds"] = @(self.recording.seconds);
    report[@"sendsRecording"] = @(self.sendsRecording && self.recording != nil);
    return report;
}

@end

void SGBugStart(void) {
    [SGCrashWatcher start];
}
