// Recaps: the story a period makes of your listening. The keys remember what was announced and
// what was already seen, and the notification says a new one came due.
#import <Foundation/Foundation.h>

#define SGKeyRecapAnnounce @"spotifyglass.recap.announce"
#define SGKeyRecapSeen @"spotifyglass.recap.seen"
#define SGKeyRecapAnnounced @"spotifyglass.recap.announced"
// What they were called under the old name; SGRecapNoteDue moves them over.
#define SGKeyRecapSeenWas @"spotipw.recap.seen"
#define SGKeyRecapAnnouncedWas @"spotipw.recap.announced"

// spotifyglass.recapDueDidChange: a weekly, monthly or yearly recap came due.
extern NSNotificationName const SGRecapDueDidChangeNotification;

@class SGRecapPeriod;

// The last finished week, as the period a recap would tell.
SGRecapPeriod *SGRecapDuePeriod(void);
// Posts SGRecapDueDidChangeNotification once per due period, remembering the one announced.
void SGRecapNoteDue(void);
// "Weekly Recap is ready" and its kind.
NSString *SGRecapDueTitle(SGRecapPeriod *period);
