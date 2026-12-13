// The artwork and cache infrastructure under the cover, logo and look pipeline: a disk cache with a
// byte cap and an age, the entries it keeps, image jobs and their waiters, cancellation tickets, the
// artwork download a ticket stands for, and the watcher that keeps a cover stand-in on the now
// playing artwork.
//
// Chroma's artwork service fetches from its own endpoints. Spour has no such backend: a local file or
// a cached image is read directly, and a remote URL is handed to SGArtworkDownload with no task, so a
// service (through SGRSetLookServiceHandler(), SGRLookKit.h) can finish it later. No network call is
// made here.
//
// Threading: the cache is safe anywhere (its reads for `read:done:` run on its own queue and answer on
// the main thread); the tickets, jobs and the watcher are main thread only.
#import <UIKit/UIKit.h>
#import "SGRCoverKit.h"

// A file in the cache: when it was written and last used, and how big it is.
@interface SGDiskEntry : NSObject
@property (nonatomic) double written;
@property (nonatomic) double used;
@property (nonatomic) unsigned long long bytes;
+ (instancetype)entryWritten:(double)written used:(double)used bytes:(unsigned long long)bytes;
@end

// A folder of files with a byte cap and a maximum age, pruned as it is used. Keys are file names.
@interface SGDiskCache : NSObject
@property (nonatomic, readonly) NSURL *folder;
- (instancetype)initWithName:(NSString *)name byteCap:(unsigned long long)byteCap maxAge:(NSTimeInterval)maxAge;
+ (instancetype)cacheNamed:(NSString *)name byteCap:(unsigned long long)byteCap maxAge:(NSTimeInterval)maxAge;
- (NSURL *)fileNamed:(NSString *)name;
- (BOOL)expired:(SGDiskEntry *)entry now:(double)now;
- (void)list;
- (void)noteFile:(NSString *)name bytes:(unsigned long long)bytes;
- (void)forget:(NSString *)name removingFile:(BOOL)remove;
- (void)prune;
- (NSInteger)stateOf:(NSString *)name;      // 0 absent, 1 fresh, 2 too old
- (BOOL)contains:(NSString *)name;
- (NSData *)dataForKey:(NSString *)key;
- (void)read:(NSString *)key done:(void (^)(NSData *data))done;
- (void)setData:(NSData *)data forKey:(NSString *)key;
- (void)removeKey:(NSString *)key;
- (NSURL *)fileForKey:(NSString *)key;
- (NSURL *)keepFile:(NSURL *)file forKey:(NSString *)key;
- (void)used:(NSString *)key;
@end

// The artwork cache the cover, logo and look stores share.
SGDiskCache *SGRSharedArtworkCache(void);

// Cancels what it was made for: a ticket is handed back with every image load.
@interface SGLoadTicket : NSObject
@property (nonatomic, readonly, getter=isCancelled) BOOL cancelled;
- (instancetype)initWithCancel:(void (^)(void))cancel;
- (void)cancel;
@end

// A page in the redesign's page pool: what it holds, how much, and how it has been used.
@interface SGPoolEntry : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic) NSInteger origin;
@property (nonatomic) NSInteger priority;
@property (nonatomic) double mb;
@property (nonatomic) NSInteger state;
@property (nonatomic, strong) UIViewController *page;
@property (nonatomic, strong) id registry;
@property (nonatomic, copy) id current;
@property (nonatomic) double predictedAt;
@property (nonatomic) double loadedAt;
@property (nonatomic) double passAt;
@property (nonatomic) double readyAt;
@property (nonatomic) double touchedAt;
@property (nonatomic) double touchLasts;
@property (nonatomic) NSUInteger passes;
@property (nonatomic) NSUInteger retries;
@property (nonatomic) double mainMs;
@property (nonatomic) double mbBefore;
@property (nonatomic, copy) NSString *look;
@property (nonatomic, copy) NSString *held;
@end

// One image being loaded, shared by everything that asked for the same key.
@class SGImageWaiter;
@interface SGImageJob : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic) NSInteger pixels;
@property (nonatomic) NSInteger level;
@property (nonatomic, strong) NSMutableArray<SGImageWaiter *> *waiters;
@property (nonatomic, strong) NSOperation *work;
@property (nonatomic, strong) NSURLSessionDataTask *task;
@property (nonatomic) double asked;
@property (nonatomic) BOOL over;
- (void)finishWithImage:(UIImage *)image error:(NSError *)error;
@end

@interface SGImageWaiter : NSObject
@property (nonatomic, strong) SGLoadTicket *ticket;
@property (nonatomic, copy) void (^done)(UIImage *image, NSError *error);
@end

// A download of one artwork, and everyone waiting on it.
@class SGArtworkWaiter;
@interface SGArtworkDownload : NSObject
@property (nonatomic, strong) NSURLSessionDownloadTask *task;
@property (nonatomic, strong) NSMutableArray<SGArtworkWaiter *> *waiting;
- (void)finishWithImage:(UIImage *)image error:(NSError *)error;
@end

@interface SGArtworkWaiter : NSObject
@property (nonatomic, copy) void (^done)(UIImage *image, NSError *error);
@end

// What a caller holds while an artwork downloads: it forwards everything to the download, and
// `cancel` cancels it.
@interface SGArtworkTicket : NSProxy
- (instancetype)initWithName:(NSString *)name download:(SGArtworkDownload *)download waiter:(SGArtworkWaiter *)waiter task:(NSURLSessionTask *)task;
- (void)cancel;
@end

// Keeps a cover stand-in showing the now playing artwork.
@interface SGRCoverStandInWatcher : NSObject
@property (nonatomic, weak) SGRCoverStandIn *standIn;
+ (instancetype)watcherForStandIn:(SGRCoverStandIn *)standIn;
- (void)playerStateDidChange:(id)state;
- (void)followUpNext:(id)next;
- (void)playerUpNextDidChange:(id)next;
- (void)artworkDidChange:(id)note;
- (void)coverListPanned:(id)note;
@end

// Loads an artwork into an image: from the shared cache, from a local file, or through an
// SGArtworkDownload when a service can finish it. The answer is on the main thread.
SGLoadTicket *SGRLoadArtwork(NSURL *url, void (^done)(UIImage *image, NSError *error));
