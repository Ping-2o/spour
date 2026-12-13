#import "Core/SGCore.h"
#import "SGSongFind.h"
#import "SongRecognition.h"

NSNotificationName const SGSongRecognitionFindsDidChangeNotification = @"SGSongRecognitionFindsDidChange";

static NSMutableArray<SGSongFind *> *gFinds;

NSURL *SGSongRecognitionDirectory(void) {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [[support URLByAppendingPathComponent:@"Spour" isDirectory:YES]
            URLByAppendingPathComponent:@"SongRecognition" isDirectory:YES];
}

static NSURL *findsURL(void) {
    return [SGSongRecognitionDirectory() URLByAppendingPathComponent:@"finds.plist"];
}

static void loadFinds(void) {
    if (gFinds) return;
    gFinds = [NSMutableArray array];
    NSArray *saved = [NSArray arrayWithContentsOfURL:findsURL()];
    for (NSDictionary *plist in saved) {
        SGSongFind *find = [SGSongFind findFrom:plist];
        if (find) [gFinds addObject:find];
    }
}

static void saveFinds(void) {
    [NSFileManager.defaultManager createDirectoryAtURL:SGSongRecognitionDirectory()
                          withIntermediateDirectories:YES attributes:nil error:nil];
    NSMutableArray *out = [NSMutableArray array];
    for (SGSongFind *find in gFinds) [out addObject:find.plist];
    if (![out writeToURL:findsURL() atomically:YES]) SGLog(@"song recognition: the finds list could not be saved");
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:SGSongRecognitionFindsDidChangeNotification object:nil];
    });
}

NSInteger SGSongRecognitionKeepDays(void) {
    NSInteger days = SGInt(SGSongRecognitionKeyKeepDays, 7);
    return days > 0 ? days : 7;
}

void SGSongRecognitionSetKeepDays(NSInteger days) {
    SGSetInt(SGSongRecognitionKeyKeepDays, MAX(1, days));
}

BOOL SGSongRecognitionSavesRecordings(void) { return SGFlag(SGSongRecognitionKeySaveRecordings, NO); }
BOOL SGSongRecognitionAutoSyncs(void) { return SGFlag(SGSongRecognitionKeyAutoSync, NO); }
BOOL SGSongRecognitionHaptics(void) { return SGFlag(SGSongRecognitionKeyHaptic, YES); }
BOOL SGSongRecognitionShowsLyrics(void) { return SGFlag(SGSongRecognitionKeyLyrics, YES); }
BOOL SGSongRecognitionAutoPlays(void) { return SGFlag(SGSongRecognitionKeyAutoPlay, NO); }
BOOL SGSongRecognitionHasAsked(void) { return SGFlag(SGSongRecognitionKeyAsked, NO); }
void SGSongRecognitionSetAsked(BOOL asked) { SGSetEnabled(SGSongRecognitionKeyAsked, asked); }

NSArray<SGSongFind *> *SGSongRecognitionFinds(void) {
    loadFinds();
    return gFinds.copy;
}

void SGSongRecognitionAddFind(SGSongFind *find) {
    if (!find) return;
    loadFinds();
    [gFinds removeObject:find];
    [gFinds insertObject:find atIndex:0];
    saveFinds();
    SGSongRecognitionSweepRecordings();
}

void SGSongRecognitionRemoveFind(SGSongFind *find) {
    if (!find) return;
    loadFinds();
    [NSFileManager.defaultManager removeItemAtURL:find.audioURL error:nil];
    [gFinds removeObject:find];
    saveFinds();
}

void SGSongRecognitionClearFinds(void) {
    loadFinds();
    for (SGSongFind *find in gFinds) [NSFileManager.defaultManager removeItemAtURL:find.audioURL error:nil];
    [gFinds removeAllObjects];
    saveFinds();
}

NSInteger SGSongRecognitionSweepRecordings(void) {
    loadFinds();
    NSDate *cutoff = [NSDate dateWithTimeIntervalSinceNow:-SGSongRecognitionKeepDays() * 86400];
    NSInteger swept = 0;
    for (SGSongFind *find in gFinds) {
        if (find.date && [find.date compare:cutoff] == NSOrderedAscending) {
            NSURL *url = find.audioURL;
            if ([NSFileManager.defaultManager fileExistsAtPath:url.path] &&
                [NSFileManager.defaultManager removeItemAtURL:url error:nil]) swept++;
        }
    }
    return swept;
}
