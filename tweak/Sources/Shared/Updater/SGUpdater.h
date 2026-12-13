// Updater: Chroma's update page and what stands behind it, brought to Spour without its backend.
// The release list, a certificate and a bug report come from a service handler
// (SGUpdateServiceHandler). Spour installs none by default, so every ask answers
// SGUpdateServiceUnavailable and nothing here touches the network.
//
// The endpoints Chroma's own service speaks, kept for whoever writes a handler:
//   releases     https://chroma.pw/api/update
//   crash        https://chroma.pw/api/crash
//   certificate  https://chroma.pw/api/certificate?services=2
//   certificate  https://chroma.pw/go/cert
//   flare        https://chroma.pw/go/flare
//   releases     the project's GitHub Releases page (SGRepoURL + /releases)
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

extern NSString *const SGUpdateEndpointReleases;
extern NSString *const SGUpdateEndpointCrash;
extern NSString *const SGUpdateEndpointCertificate;
extern NSString *const SGUpdateEndpointCertificateShort;
extern NSString *const SGUpdateEndpointFlare;
extern NSString *const SGUpdateReleasesPage;

// The Spotify this build is made for. docs/tweaks.md and the README name it; a mismatch is a warning,
// not a refusal, because most of the mod still works a version either side.
extern NSString *const SGSupportedSpotifyVersion;

// Cached state, all under the one prefix the reset sweeps. The switches read elsewhere keep their
// own keys in their feature's header.
extern NSString *const SGKeyUpdateChecked;   // spotifyglass.update.checked: the last check, as a time
extern NSString *const SGKeyUpdateNotice;    // spotifyglass.update.notice: what the last check said
extern NSString *const SGKeyUpdateReleases;  // spotifyglass.update.releases: the last releases, as JSON
extern NSString *const SGKeyUpdateTold;      // spotifyglass.update.told: the version last shown in What's New
// The notification App/About/Update.m posts after a check, on the main thread.
extern NSString *const SGUpdateCheckedNotification;

// Warnings said once per cause, and the two iPhone Duo keys.
extern NSString *const SGKeySpotifyVersionWarned;   // spotifyglass.spotifyversion.warned
extern NSString *const SGKeyEeveeWarned;            // spotifyglass.eevee.warned
extern NSString *const SGKeyLiveContainerWarned;    // spotifyglass.livecontainer.warned
extern NSString *const SGKeyDuoCompatibility;       // spotifyglass.duo.compatibility
extern NSString *const SGKeyDuoPromptSeen;          // spotifyglass.duo.promptSeen

#pragma mark - models

// One line of a release's notes: a kind ("added", "fixed", ...), the words, and a link when it has one.
@interface SGUpdateChange : NSObject
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *url;
@end

// One row of the update page. `key` makes it a switch (read through SGFlag and written on toggle);
// `value` reads out on the right; `action` runs on tap.
@interface SGUpdateRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *(^value)(void);
@property (nonatomic, copy) void (^action)(void);
@end

// A titled group of rows, with a footer under it.
@interface SGUpdateGroup : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *footer;
@property (nonatomic, copy) NSArray<SGUpdateRow *> *rows;
@end

// One release: its version without a leading v, the date as the service wrote it, its page and notes.
@interface SGUpdateRelease : NSObject
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *date;
@property (nonatomic, copy) NSString *url;
@property (nonatomic, copy) NSArray<SGUpdateChange *> *changes;
+ (instancetype)releaseWithDictionary:(NSDictionary *)dictionary;
- (NSDictionary *)dictionaryRepresentation;
@end

// One line of What's New: a version, a symbol, a title and a line, plus the settings page it opens
// and whether it is for phones or pads only.
@interface SGWhatsNewEntry : NSObject
@property (nonatomic, copy) NSString *version;
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *line;
@property (nonatomic, copy) NSString *settings;
@property (nonatomic, copy) UIViewController *(^page)(void);
@property (nonatomic) BOOL phoneOnly;
@property (nonatomic) BOOL padOnly;
@end

#pragma mark - the service

extern NSErrorDomain const SGUpdateServiceErrorDomain;
typedef NS_ENUM(NSInteger, SGUpdateServiceError) {
    SGUpdateServiceUnavailable = 1,   // no handler is installed, or it has no backend
    SGUpdateServiceNotSignedIn,
    SGUpdateServiceDeclined,
};

// Everything that would leave the phone goes through one of these. A handler is optional
// (@optional) so a partial one can be installed: an unimplemented ask answers unavailable.
@protocol SGUpdateService <NSObject>
@optional
- (void)fetchReleases:(void (^)(NSArray<SGUpdateRelease *> *releases, NSError *error))reply;
- (void)fetchCertificateForServices:(void (^)(NSDictionary *info, NSError *error))reply;
- (void)sendReport:(NSDictionary *)report reply:(void (^)(NSDictionary *answer, NSError *error))reply;
- (void)uploadRecordingAtURL:(NSURL *)url reply:(void (^)(NSString *remote, NSError *error))reply;
- (void)fetchSentReports:(void (^)(NSArray<NSDictionary *> *reports, NSError *error))reply;
@end

// The installed handler, nil until one is set. SGUpdateServiceHandler is the hook: a build with a
// backend sets one at launch, and every page and report goes through it rather than a URL of its own.
id<SGUpdateService> SGUpdateServiceHandler(void);
void SGSetUpdateServiceHandler(id<SGUpdateService> handler);

// The answer an uninstalled or partial handler gives.
NSError *SGUpdateServiceUnavailableError(void);

#pragma mark - the updater

// Stands in for Chroma's Swift `SGUpdater` namespace. It holds this build's version, the releases the
// last check found and whether one of them is newer.
@interface SGUpdater : NSObject
@property (class, readonly) SGUpdater *shared;
@property (nonatomic, copy) NSString *currentVersion;
@property (nonatomic, copy) NSArray<SGUpdateRelease *> *releases;
@property (nonatomic, readonly) SGUpdateRelease *newestRelease;   // nil with no releases
@property (nonatomic, readonly) BOOL updateAvailable;             // a release newer than this build
- (void)refreshWithReply:(void (^)(NSArray<SGUpdateRelease *> *releases, NSError *error))reply;
- (void)noteSeen;   // stores the newest version under SGKeyUpdateTold
+ (BOOL)version:(NSString *)candidate isNewerThan:(NSString *)current;
@end

// What makes this install awkward, one object per cause, empty when nothing does. The title and
// message are what the row and the alert show; `key` is the warning said once per cause.
@interface SGIncompatibility : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *message;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *stamp;
+ (NSArray<SGIncompatibility *> *)all;
@end

// The update page, and What's New, both in App/Updater.
UIViewController *SGUpdatePage(void);
UIViewController *SGWhatsNewPage(NSArray<SGWhatsNewEntry *> *lead, BOOL afterUpdate, UIViewController *from);

// The bug side, in App/BugReport. `SGBugStart` registers the crash watcher; the pages are the
// shook-phone report, the reports already sent and the crash question.
void SGBugStart(void);
UIViewController *SGBugReportPageForShake(void);
UIViewController *SGSentReportsViewController(void);
UIViewController *SGCrashReportPage(void);
