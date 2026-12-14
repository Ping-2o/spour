// The bug side: what a shook-phone report is made of (a screenshot, a layout description, the
// settings, battery use), a screen recording with a poster, and the crash watcher that offers a
// report after Spotify dies. The pages that show them are in App/BugReport/SGBugPages.m.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

// What a report attaches, gathered when the phone is shaken. Any part can be left out.
@interface SGBugCapture : NSObject
@property (nonatomic, strong) UIImage *image;           // the screenshot, if one was taken
@property (nonatomic, strong) NSData *screenshot;       // the same, as PNG
@property (nonatomic, copy) NSString *layout;           // the view tree, with text as its length only
@property (nonatomic, copy) NSString *screen;           // the top view controller's class
@property (nonatomic, strong) NSMutableDictionary *state;   // the mod's switches, secrets left out
@property (nonatomic, strong) NSDictionary *energy;     // device, battery and uptime
+ (instancetype)capture;
// The text of a view tree, for the capture and for anyone debugging it: classes, frames, alpha and
// accessibility ids, and a text's length rather than its words.
+ (NSString *)layoutTextForView:(UIView *)view;
+ (NSDictionary *)stateNow;
+ (NSDictionary *)energyNow;
@end

// A screen recording kept for a report: the video, its poster and length, and Spotify's log lines
// that went with it. Recording itself is ReplayKit's and runs only on the phone.
@interface SGBugRecording : NSObject
@property (nonatomic, strong) NSURL *video;
@property (nonatomic, strong) NSData *track;    // the log lines, as the recording's companion
@property (nonatomic, strong) UIImage *poster;
@property (nonatomic) double seconds;
+ (instancetype)recordingWithVideo:(NSURL *)video;
+ (void)sg_stop;                                // ends a recording and posts SGBugRecordingStopped
@end

extern NSString *const SGBugRecordingStopped;

// MetricKit's crash and hang diagnostics, kept for the next launch's question. Only started where
// the framework is there (iOS 14+), and it holds the last few payloads in the defaults.
extern NSString *const SGCrashReportedNotification;
extern NSString *const SGKeyCrashReport;
// Set by the crash question's "Don't ask again": it is not shown after the next crash either.
extern NSString *const SGKeyCrashDontAsk;

@interface SGCrashWatcher : NSObject
@property (class, readonly) SGCrashWatcher *shared;
+ (void)start;
// The last crash's note: its exception, its signal and when, nil when there is none.
+ (NSString *)lastCrashNote;
+ (void)clearLastCrash;
@end

// The report a page builds and a service sends: the note, the devices and the attachments it has.
@interface SGBugReport : NSObject
@property (nonatomic, copy) NSString *note;
@property (nonatomic, strong) SGBugCapture *capture;
@property (nonatomic, strong) SGBugRecording *recording;
@property (nonatomic) BOOL sendsRecording;
@property (nonatomic, readonly) NSInteger attachedCount;
- (NSDictionary *)dictionaryRepresentation;
@end
