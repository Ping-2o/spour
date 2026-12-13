// Polls the player and sends the activity a new state only when what its view shows changes: the
// lyrics' line, its translation and what is up next, the control menu's tab, track, shuffle, repeat or
// sleep timer, the cover and its colours, the progress bar, or a pause. The view is read on every
// tick, so picking another one shows within a tick. Spotify keeps playing in the background, so the
// timer keeps running there too, and with it the sleep timer. The activity is started only while the
// app is in front, the one place ActivityKit allows it.
#import <MediaPlayer/MediaPlayer.h>
#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Sing/SGSingController.h"
#import "LiveActivity.h"

API_AVAILABLE(ios(17.0))
@interface SGLiveActivityContent : NSObject
@property (nonatomic) NSInteger view;
@property (nonatomic) NSInteger textSize;
@property (nonatomic) BOOL paused;
@property (nonatomic) BOOL centered;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSArray<NSString *> *titles;
@property (nonatomic, copy) NSArray<NSString *> *artists;
@property (nonatomic, copy) NSArray<NSString *> *uris;
@property (nonatomic) BOOL cover;
@property (nonatomic, copy) NSData *artwork;
@property (nonatomic) NSInteger accent;
@property (nonatomic) NSInteger background;
@property (nonatomic) BOOL hasProgress;
@property (nonatomic) double elapsed;
@property (nonatomic) double duration;
@property (nonatomic, copy) NSDate *progressStart;
@property (nonatomic, copy) NSDate *progressEnd;
@property (nonatomic, copy) NSString *line;
@property (nonatomic, copy) NSString *nextLine;
@property (nonatomic, copy) NSString *translation;
@property (nonatomic) NSInteger tab;
@property (nonatomic) BOOL shuffle;
@property (nonatomic) NSInteger repeatMode;
@property (nonatomic, copy) NSDate *timerEnd;
@property (nonatomic) BOOL timerEndOfTrack;
@end

API_AVAILABLE(ios(17.0))
@interface SGLiveActivityBridge : NSObject
@property (class, nonatomic, readonly) BOOL allowed;
@property (class, nonatomic, readonly) BOOL isShowing;
+ (void)show:(SGLiveActivityContent *)content;
+ (void)end;
+ (void)endBeforeExit;
@end

// The Swift face of the intents' answer closure. Set here so every tap runs in Spotify's process.
API_AVAILABLE(ios(17.0))
@interface SGShortcutsBridge : NSObject
+ (void)setAnswer:(NSDictionary<NSString *, NSString *> *(^)(NSString *name, NSString *value))answer;
@end

// The control menu's tabs, SGLyricsAttributes.Tab's values.
typedef NS_ENUM(NSInteger, SGLiveActivityTab) {
    SGLiveActivityTabControls = 0,
    SGLiveActivityTabQueue,
    SGLiveActivityTabTimer,
};

static const NSTimeInterval kTick = 0.25;
// Paused, the only thing on the card that still moves is the sleep timer, and a slower tick catches
// its end well within the second the card shows. Four ticks a second for a still card is a wake up
// eighty times a minute for a picture that does not change.
static const NSTimeInterval kPausedTick = 1;
// Past a line's sung end by this much, with the next line at least this far off, the line gives way to a note.
static const NSInteger kBreakMs = 4000;
// Seconds between attempts to start one, so a refused request (activities turned off) is not retried every tick.
static const NSTimeInterval kStartRetry = 10;
// Tracks up next: the queue view shows four on the lock screen (three in the Dynamic Island), the
// control menu's queue tab three.
static const NSUInteger kUpNextQueue = 4;
static const NSUInteger kUpNextPanel = 3;
// The end of track timer pauses this close to the end, so the next track never starts.
static const NSInteger kEndOfTrackMs = 500;
// The cover is small and heavily compressed: a Live Activity's state has a 4 KB budget.
static const CGFloat kCoverSide = 48;

static NSTimer *sg_timer;
static NSTimeInterval sg_tickEvery;
static NSString *sg_shown;
static NSString *sg_missingLyrics;
static NSDate *sg_lastStart;
static SGLiveActivityTab sg_tab;
// The sleep timer: an end, or the end of the track it was set on.
static NSDate *sg_sleepEnd;
static NSString *sg_sleepTrack;
// The cover of the track it belongs to, and the colours taken from it.
static NSString *sg_artworkTrack;
static NSData *sg_artwork;
static NSInteger sg_accent;
static NSInteger sg_background;

static void tick(void) API_AVAILABLE(ios(17.0));

// An NSTimer cannot be asked to change pace, so changing it is putting one down and another up.
static void startTimer(NSTimeInterval every) API_AVAILABLE(ios(17.0)) {
    [sg_timer invalidate];
    sg_tickEvery = every;
    sg_timer = [NSTimer timerWithTimeInterval:every repeats:YES block:^(NSTimer *t) { tick(); }];
    [NSRunLoop.mainRunLoop addTimer:sg_timer forMode:NSRunLoopCommonModes];
}

// Sends `shown`, what the activity is to show as one string, unless it is showing that already; starts
// the activity when there is none and the app is in front.
static void send(NSString *shown, void (^show)(void)) API_AVAILABLE(ios(17.0)) {
    if (SGLiveActivityBridge.isShowing) {
        if ([shown isEqualToString:sg_shown]) return;
    } else {
        if (UIApplication.sharedApplication.applicationState != UIApplicationStateActive) return;
        if (sg_lastStart && -sg_lastStart.timeIntervalSinceNow < kStartRetry) return;
        sg_lastStart = [NSDate date];
    }
    sg_shown = shown;
    show();
}

// A track's URI as a string; the player hands out NSURL or NSString.
static NSString *uriOf(SPTPlayerTrack *track) {
    id uri = track.URI;
    if ([uri isKindOfClass:NSURL.class]) return [(NSURL *)uri absoluteString];
    return [uri isKindOfClass:NSString.class] ? uri : nil;
}

// The state's tracks up next, skipping what is not a track or has no title or URI.
static NSArray<SPTPlayerTrack *> *upNext(SPTPlayerState *state) {
    NSMutableArray<SPTPlayerTrack *> *tracks = [NSMutableArray array];
    id future = [state respondsToSelector:@selector(future)] ? state.future : nil;
    for (id track in [future isKindOfClass:NSArray.class] ? future : @[]) {
        if (![track isKindOfClass:objc_getClass("SPTPlayerTrack")]) continue;
        if (![(SPTPlayerTrack *)track trackTitle].length || !uriOf(track)) continue;
        [tracks addObject:track];
    }
    return tracks;
}

// 0 off, 1 the playlist or album, 2 the track.
static NSInteger repeatModeOf(SPTPlayerOptions *options) {
    return options.repeatingTrack ? 2 : options.repeatingContext ? 1 : 0;
}

// The line being sung, its translation and the one after it; before the first line, between lines and
// without lyrics at all, a note holds the place.
static NSString *lyricsLine(NSString *trackID, NSString **translation, NSString **next) {
    NSArray<SGKaraokeLine *> *lines = SGKaraokeLinesForTrack(trackID);
    if (!lines) {
        SGKaraokeRequestLyrics(trackID);
        if (trackID && ![trackID isEqualToString:sg_missingLyrics]) {
            sg_missingLyrics = trackID;
            SGLog(@"live activity: no lyrics yet for %@", trackID);
        }
    }
    *translation = @"";
    // Plain text has no line being sung: the note, as for a track with no lyrics.
    if (lines && SGKaraokeLinesTiming(lines) == SGKaraokeTimingNone) lines = nil;
    NSInteger position = SGKaraokePositionMs();
    // With two voices at once, the one that came in first, and the one singing over it as the next.
    NSInteger index = SGKaraokeLeadLine(lines, position);
    *next = index + 1 < (NSInteger)lines.count ? SGKaraokeLineText(lines[index + 1]) : @"";
    if (index < 0) return @"♪";
    SGKaraokeLine *current = lines[index];
    *translation = current.translation ?: @"";
    BOOL nextFarOff = index + 1 == (NSInteger)lines.count || lines[index + 1].start - position > kBreakMs;
    return position > current.end + kBreakMs && nextFarOff ? @"♪" : SGKaraokeLineText(current);
}

// The playing cover as tiny JPEG bytes, and the colours in it. A track whose cover was found is
// remembered; one whose cover is still missing is asked again next tick, since the now playing
// artwork often arrives a moment after the track changes.
static void coverFor(NSString *trackID) {
    if (trackID && sg_artwork && [sg_artworkTrack isEqualToString:trackID]) return;
    if (!(trackID && [sg_artworkTrack isEqualToString:trackID])) {
        sg_artworkTrack = nil;
        sg_artwork = nil;
        sg_accent = 0;
        sg_background = 0;
    }
    id artwork = MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo[MPMediaItemPropertyArtwork];
    if (![artwork isKindOfClass:objc_getClass("MPMediaItemArtwork")]) return;
    UIImage *image = [(MPMediaItemArtwork *)artwork imageWithSize:CGSizeMake(kCoverSide * 2, kCoverSide * 2)];
    if (!image) return;
    UIGraphicsImageRendererFormat *format = UIGraphicsImageRendererFormat.defaultFormat;
    format.scale = 1;
    format.opaque = YES;
    UIImage *small = [[[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(kCoverSide, kCoverSide) format:format]
        imageWithActions:^(UIGraphicsImageRendererContext *context) {
            [image drawInRect:CGRectMake(0, 0, kCoverSide, kCoverSide)];
        }];
    sg_artwork = UIImageJPEGRepresentation(small, 0.5);
    if (sg_artwork.length > 2600) sg_artwork = UIImageJPEGRepresentation(small, 0.3);

    unsigned char pixel[4] = {0};
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGContextRef context = CGBitmapContextCreate(pixel, 1, 1, 8, 4, space, (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
    CGContextDrawImage(context, CGRectMake(0, 0, 1, 1), small.CGImage);
    CGContextRelease(context);
    CGColorSpaceRelease(space);
    sg_accent = ((NSInteger)pixel[0] << 16) | ((NSInteger)pixel[1] << 8) | pixel[2];
    sg_background = ((NSInteger)(pixel[0] * 0.3) << 16) | ((NSInteger)(pixel[1] * 0.3) << 8) | (NSInteger)(pixel[2] * 0.3);
    sg_artworkTrack = trackID;
}

static void clearSleepTimer(void) {
    sg_sleepEnd = nil;
    sg_sleepTrack = nil;
}

// Pauses once the sleep timer is up: at its end, or just before the end of the track it was set on
// (on the next track, should the length not be known).
static void checkSleepTimer(id<SPTPlayer> player, SPTPlayerState *state, NSString *trackID) {
    BOOL up = NO;
    if (sg_sleepEnd) {
        up = sg_sleepEnd.timeIntervalSinceNow <= 0;
    } else if (sg_sleepTrack) {
        double duration = [state respondsToSelector:@selector(duration)] ? state.duration : 0;
        NSInteger position = SGKaraokePositionMs();
        up = ![trackID isEqualToString:sg_sleepTrack]
            || (duration > 0 && position >= 0 && duration * 1000 - position < kEndOfTrackMs);
    }
    if (!up) return;
    clearSleepTimer();
    if (!state.isPaused) [player pause:nil];
    SGLog(@"live activity: sleep timer up, paused");
}

static void tick(void) API_AVAILABLE(ios(17.0)) {
    id<SPTPlayer> player = SGKaraokePlayer();
    SPTPlayerState *state = player.state;
    SPTPlayerTrack *track = state.track;
    if (!track.trackTitle.length) return;
    NSString *trackID = SGKaraokePlayingTrack();
    checkSleepTimer(player, state, trackID);

    NSInteger view = SGInt(SGKeyLiveActivityView, SGLiveActivityLyrics);
    BOOL paused = state.isPaused;
    NSTimeInterval every = paused ? kPausedTick : kTick;
    if (sg_timer && sg_tickEvery != every) startTimer(every);
    NSString *line = @"", *next = @"", *translation = @"";
    if (view == SGLiveActivityLyrics) {
        line = lyricsLine(trackID, &translation, &next);
        if (!SGEnabled(SGKeyLiveActivityTranslation)) translation = @"";
    }

    NSMutableArray<NSString *> *titles = [NSMutableArray array], *artists = [NSMutableArray array], *uris = [NSMutableArray array];
    if (view != SGLiveActivityLyrics) {
        NSUInteger limit = view == SGLiveActivityQueue ? kUpNextQueue : kUpNextPanel;
        for (SPTPlayerTrack *upcoming in upNext(state)) {
            if (titles.count == limit) break;
            [titles addObject:upcoming.trackTitle];
            [artists addObject:upcoming.artistName ?: @""];
            [uris addObject:uriOf(upcoming)];
        }
    }

    coverFor(trackID);
    BOOL artworkOn = SGEnabled(SGKeyLiveActivityArtwork) && sg_artwork.length > 0;
    BOOL colorsOn = SGEnabled(SGKeyLiveActivityColors) && artworkOn;

    double position = state.position, duration = state.duration;
    BOOL progressOn = SGEnabled(SGKeyLiveActivityProgress) && duration > 0 && position >= 0;
    NSDate *progressStart = nil, *progressEnd = nil;
    if (progressOn && !paused) {
        progressStart = [NSDate dateWithTimeIntervalSinceNow:-position];
        progressEnd = [progressStart dateByAddingTimeInterval:duration];
    }

    BOOL panel = view == SGLiveActivityPanel;
    NSString *title = panel ? track.trackTitle : @"", *artist = panel ? track.artistName ?: @"" : @"";
    BOOL shuffle = panel && state.options.shufflingContext;
    NSInteger repeatMode = panel ? repeatModeOf(state.options) : 0;
    NSInteger tab = panel ? sg_tab : 0;
    NSDate *sleepEnd = sg_sleepEnd;
    BOOL endOfTrack = sg_sleepTrack != nil;
    NSInteger textSize = MAX(0, MIN(2, SGInt(SGKeyLiveActivityTextSize, 1)));
    BOOL centered = SGInt(SGKeyLiveActivityAlignment, 0) == 1;

    NSMutableArray<NSString *> *parts = [NSMutableArray arrayWithObjects:@(view).stringValue, paused ? @"1" : @"0",
        line, translation, next, @(tab).stringValue, title, artist, shuffle ? @"1" : @"0", @(repeatMode).stringValue,
        @((long long)sleepEnd.timeIntervalSince1970).stringValue, endOfTrack ? @"1" : @"0",
        @(textSize).stringValue, centered ? @"1" : @"0", @(artworkOn ? sg_artwork.length : 0).stringValue,
        @(colorsOn ? sg_accent : 0).stringValue, @(progressOn ? (long long)position : -1).stringValue, nil];
    for (NSUInteger i = 0; i < titles.count; i++) [parts addObject:[NSString stringWithFormat:@"%@\t%@\t%@", titles[i], artists[i], uris[i]]];
    send([parts componentsJoinedByString:@"\n"], ^{
        SGLiveActivityContent *content = [SGLiveActivityContent new];
        content.view = view;
        content.textSize = textSize;
        content.paused = paused;
        content.centered = centered;
        content.title = title;
        content.artist = artist;
        content.titles = titles;
        content.artists = artists;
        content.uris = uris;
        content.cover = artworkOn;
        content.artwork = artworkOn ? sg_artwork : nil;
        content.accent = colorsOn ? sg_accent : 0;
        content.background = colorsOn ? sg_background : 0;
        content.hasProgress = progressOn;
        content.elapsed = position;
        content.duration = duration;
        content.progressStart = progressStart;
        content.progressEnd = progressEnd;
        content.line = line;
        content.nextLine = next;
        content.translation = translation;
        content.tab = tab;
        content.shuffle = shuffle;
        content.repeatMode = repeatMode;
        content.timerEnd = sleepEnd;
        content.timerEndOfTrack = endOfTrack;
        [SGLiveActivityBridge show:content];
    });
}

// A tap on a track up next: skips ahead to it, found again by its URI in case the queue moved since
// the card was drawn.
static void playQueued(NSString *uri) {
    id<SPTPlayer> player = SGKaraokePlayer();
    SPTPlayerTrack *target = nil;
    for (SPTPlayerTrack *track in upNext(player.state)) {
        if ([uriOf(track) isEqualToString:uri]) { target = track; break; }
    }
    if (!target || ![player respondsToSelector:@selector(skipToNextTrackWithOptions:track:)]) {
        SGLog(@"live activity: cannot play %@ (in the queue: %@, player %@)", uri, target ? @"yes" : @"no", player ? NSStringFromClass([player class]) : @"nil");
        return;
    }
    id result = [player skipToNextTrackWithOptions:nil track:target];
    SGLog(@"live activity: play %@ -> %@", uri, result);
}

// The like button has no player command we know of, so try Spotify's own object by common selectors.
static BOOL likeCurrentTrack(void) {
    id<SPTPlayer> player = SGKaraokePlayer();
    for (NSString *name in @[@"toggleLike", @"likeCurrentTrack", @"setLiked:"]) {
        SEL selector = NSSelectorFromString(name);
        if (![player respondsToSelector:selector]) continue;
        if ([name hasSuffix:@":"]) ((void (*)(id, SEL, BOOL))objc_msgSend)(player, selector, YES);
        else ((void (*)(id, SEL))objc_msgSend)(player, selector);
        return YES;
    }
    SGLog(@"live activity: like: no like command on %@", player ? NSStringFromClass([player class]) : @"nil");
    return NO;
}

// A tap in the control menu, one of SGLiveActivityActionIntent's actions.
static void runAction(NSString *action) {
    id<SPTPlayer> player = SGKaraokePlayer();
    SPTPlayerState *state = player.state;
    NSArray<NSString *> *parts = [action componentsSeparatedByString:@":"];
    NSString *name = parts.firstObject, *value = parts.count > 1 ? parts[1] : @"";
    id result = nil;
    if ([name isEqualToString:@"tab"]) {
        sg_tab = MAX(SGLiveActivityTabControls, MIN(SGLiveActivityTabTimer, value.integerValue));
    } else if ([name isEqualToString:@"toggle"]) {
        result = state.isPaused ? [player resume:nil] : [player pause:nil];
    } else if ([name isEqualToString:@"previous"]) {
        result = [player skipToPreviousTrackWithOptions:nil];
    } else if ([name isEqualToString:@"next"]) {
        result = [player skipToNextTrackWithOptions:nil];
    } else if ([name isEqualToString:@"shuffle"]) {
        result = [player setShufflingContext:!state.options.shufflingContext];
    } else if ([name isEqualToString:@"repeat"]) {
        // Off, then the playlist or album, then the track, then off again, the way Spotify's button goes.
        switch (repeatModeOf(state.options)) {
            case 0: result = [player setRepeatingContext:YES]; break;
            case 1: result = [player setRepeatingTrack:YES]; break;
            default:
                [player setRepeatingTrack:NO];
                result = [player setRepeatingContext:NO];
        }
    } else if ([name isEqualToString:@"timer"]) {
        if ([value isEqualToString:@"cancel"] || [value isEqualToString:@"off"]) {
            clearSleepTimer();
        } else if ([value isEqualToString:@"track"] || [value isEqualToString:@"endOfTrack"]) {
            clearSleepTimer();
            sg_sleepTrack = SGKaraokePlayingTrack();
        } else if ([value isEqualToString:@"add"]) {
            NSDate *from = sg_sleepEnd && sg_sleepEnd.timeIntervalSinceNow > 0 ? sg_sleepEnd : [NSDate date];
            sg_sleepEnd = [from dateByAddingTimeInterval:15 * 60];
        } else {
            NSInteger minutes = [value isEqualToString:@"hour"] ? 60 : value.integerValue;
            if (minutes > 0) {
                clearSleepTimer();
                sg_sleepEnd = [NSDate dateWithTimeIntervalSinceNow:minutes * 60];
            }
        }
    } else {
        SGLog(@"live activity: unknown action %@", action);
        return;
    }
    SGLog(@"live activity: %@ -> %@", action, result);
}

// One dispatcher for every intent in LiveActivityShared.swift. answer returns nil for a refusal.
static NSDictionary<NSString *, NSString *> *answer(NSString *name, NSString *value) API_AVAILABLE(ios(17.0)) {
    if ([name isEqualToString:@"action"]) {
        runAction(value);
        if (sg_timer) tick();
    } else if ([name isEqualToString:@"play"]) {
        playQueued(value);
    } else if ([name isEqualToString:@"next"] || [name isEqualToString:@"previous"] || [name isEqualToString:@"toggle"]) {
        runAction(name);
        if (sg_timer) tick();
    } else if ([name isEqualToString:@"timer"]) {
        runAction([@"timer:" stringByAppendingString:value]);
        if (sg_timer) tick();
    } else if ([name isEqualToString:@"sing"]) {
        BOOL on = [value isEqualToString:@"on"] ? YES : [value isEqualToString:@"off"] ? NO : !SGSingEnabled();
        SGSingSetEnabled(on);
    } else if ([name isEqualToString:@"like"]) {
        likeCurrentTrack();
    } else if ([name isEqualToString:@"recognize"]) {
        // The intent opens Spotify; nothing else to do here.
    } else {
        SGLog(@"live activity: unknown intent %@ %@", name, value);
        return nil;
    }
    return @{@"ok": @"1"};
}

// Installs the answer closure even when the card is off: Control Center, Siri and Shortcuts reach the
// same intents, and the player commands work without an activity.
static void installAnswer(void) API_AVAILABLE(ios(17.0)) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // The intents can run off the main thread; the player and the timer are main-thread only.
        [SGShortcutsBridge setAnswer:^NSDictionary<NSString *, NSString *> *(NSString *name, NSString *value) {
            if (NSThread.isMainThread) return answer(name, value);
            dispatch_async(dispatch_get_main_queue(), ^{ answer(name, value); });
            return @{@"ok": @"1"};
        }];
    });
}

void SGSetLiveActivityEnabled(BOOL on) {
    if (@available(iOS 17.0, *)) {
        [sg_timer invalidate];
        sg_timer = nil;
        sg_shown = nil;
        sg_lastStart = nil;
        clearSleepTimer();
        if (!on) {
            [SGLiveActivityBridge end];
            SGLog(@"live activity: off");
            return;
        }
        startTimer(kTick);
        SGLog(@"live activity: on");
    }
}

%ctor {
    if (@available(iOS 17.0, *)) {
        // It was the redesign's alone until it moved to Shared/; whoever had it on keeps it on.
        SGMigrateKey(SGKeyLiveActivityWas, SGKeyLiveActivity);
        SGMigrateKey(SGKeyLiveActivityViewWas, SGKeyLiveActivityView);
        BOOL on = SGFlag(SGKeyLiveActivity, NO);
        installAnswer();
        // Off, one left from a launch before the switch went off is ended.
        dispatch_async(dispatch_get_main_queue(), ^{
            if (on) SGSetLiveActivityEnabled(YES);
            else [SGLiveActivityBridge end];
        });
    }
}
