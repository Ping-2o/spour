// Compatibility: the three warnings about the install itself, said once per cause and always
// listed on the Updates page. The detection (and the SGIncompatibility model) is Shared/Updater's;
// this file only presents it, at launch and as rows, and stamps the spotifyglass.*.warned key so a
// cause is not said twice.
#import "Compatibility.h"
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"

static NSMutableArray<SGIncompatibility *> *SGWarningQueue;
static BOOL SGShowingWarning;

static void SGCompatibilityShow(SGIncompatibility *item, void (^done)(void)) {
    UIViewController *from = SGTopController();
    if (!from) {
        if (done) done();
        return;
    }
    if (item.key.length) [NSUserDefaults.standardUserDefaults setObject:item.stamp ?: @"" forKey:item.key];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:item.title
                                                                   message:item.message
                                                            preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        if (!done) return;
        // The next alert cannot go up until this one has left the screen.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), done);
    }]];
    [from presentViewController:alert animated:YES completion:nil];
}

static void SGCompatibilityShowNext(void) {
    if (SGShowingWarning || SGWarningQueue.count == 0) return;
    SGShowingWarning = YES;
    SGIncompatibility *item = SGWarningQueue.firstObject;
    [SGWarningQueue removeObjectAtIndex:0];
    SGCompatibilityShow(item, ^{
        SGShowingWarning = NO;
        SGCompatibilityShowNext();
    });
}

void SGPresentCompatibilityWarningsIfNeeded(void) {
    if (SGShowingWarning || SGWarningQueue.count) return;
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSMutableArray<SGIncompatibility *> *pending = [NSMutableArray array];
    for (SGIncompatibility *item in [SGIncompatibility all]) {
        if (!item.key.length) continue;
        if ([store objectForKey:item.key]) continue;   // said once per cause
        [pending addObject:item];
    }
    if (pending.count == 0) return;
    SGWarningQueue = pending;
    SGCompatibilityShowNext();
}

NSArray<SGUpdateRow *> *SGCompatibilityUpdateRows(void) {
    NSMutableArray<SGUpdateRow *> *rows = [NSMutableArray array];
    for (SGIncompatibility *item in [SGIncompatibility all]) {
        SGUpdateRow *row = [SGUpdateRow new];
        row.title = item.title;
        row.subtitle = item.subtitle;
        row.value = ^NSString *{
            NSString *stamp = [NSUserDefaults.standardUserDefaults objectForKey:item.key];
            return stamp.length ? @"Warned" : nil;
        };
        row.action = ^{
            SGCompatibilityShow(item, nil);
        };
        [rows addObject:row];
    }
    return rows;
}

// A constructor, not a hook: the warning is about the install, not about a Spotify screen, so it
// does not wait for one. A moment after launch, so the root controller is there to present it.
__attribute__((constructor)) static void SGCompatibilityInstall(void) {
    [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidFinishLaunchingNotification
                                                    object:nil
                                                     queue:NSOperationQueue.mainQueue
                                                usingBlock:^(NSNotification *note) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            SGPresentCompatibilityWarningsIfNeeded();
        });
    }];
}
