// The ambient catalog and the files it names: what can be mixed, what is on this phone, and the
// downloads that put it there.
//
// The catalog comes from spoti.pw (JSON: scenes, sounds and the files they play), with each file's
// key and IV. A file is downloaded ciphered into Caches/Ambient, checked against its size and the
// SHA-256 of what it deciphers to, and read only through SGAmbientCipherFile. A job per file is
// queued, resumed from where it stopped and retried with a growing wait; a scene or a sound asks for
// all of its files at once and its progress is theirs together.
//
// Threading: the public reads are main thread; the transfers run on a private queue and report back
// on main.
#import <Foundation/Foundation.h>
#import "Shared/Ambient/SGAmbientCatalog.h"

@interface SGAmbientJob : NSObject
@property (nonatomic, strong) SGAmbientFile *file;
@property (nonatomic) BOOL userAsked;
@property (nonatomic) BOOL running;
@property (nonatomic) BOOL cancelled;
@property (nonatomic, copy) NSString *url;
@property (nonatomic) double expires;
@property (nonatomic) double notBefore;
@property (nonatomic) int linkAsks;
@property (nonatomic) int retries;
@property (nonatomic) int hashFailures;
@property (nonatomic) int restarts;
@property (nonatomic) unsigned long long taskID;
@property (nonatomic, strong) NSURLSessionDataTask *task;
@property (nonatomic) unsigned long long received;
@property (nonatomic, strong) NSFileHandle *handle;
@property (nonatomic) unsigned long long startOffset;
@property (nonatomic) NSInteger status;
@property (nonatomic) BOOL writeFailed;
@end

@interface SGAmbientLibrary : NSObject <NSURLSessionDataDelegate>
@property (nonatomic, readonly) NSArray<SGAmbientCatalogSound *> *sounds;
@property (nonatomic, readonly) NSArray<SGAmbientCatalogScene *> *scenes;
@property (nonatomic, readonly) NSString *problem;   // why the catalog is not here, or nil
+ (instancetype)shared;

- (BOOL)isUnlocked:(SGAmbientFile *)file;
- (BOOL)isDownloaded:(SGAmbientFile *)file;
- (NSDictionary *)keyForName:(NSString *)name;   // {key, iv, seam}, nil when it is plain
- (void)loadKeysIfNeeded;
- (void)scanDisk;
- (void)loadCache;
- (void)onMain:(dispatch_block_t)block;
- (void)notify;
- (void)notifyProgress;

- (SGAmbientCatalogSound *)soundWithID:(NSString *)identifier;
- (SGAmbientCatalogScene *)sceneWithID:(NSString *)identifier;
- (NSArray<SGAmbientFile *> *)filesOfScene:(SGAmbientCatalogScene *)scene;
- (NSArray<SGAmbientFile *> *)filesOfSound:(SGAmbientCatalogSound *)sound;
- (BOOL)allReady:(NSArray<SGAmbientFile *> *)files;
- (BOOL)sceneReady:(SGAmbientCatalogScene *)scene;
- (BOOL)soundReady:(SGAmbientCatalogSound *)sound;
- (unsigned long long)sizeOfScene:(SGAmbientCatalogScene *)scene;
- (unsigned long long)sizeOfSound:(SGAmbientCatalogSound *)sound;
- (unsigned long long)bytesOnDisk;
- (float)progressOf:(NSArray<SGAmbientFile *> *)files;
- (float)progressForScene:(SGAmbientCatalogScene *)scene;
- (float)progressForSound:(SGAmbientCatalogSound *)sound;

- (void)refreshIfStale;
- (void)refresh;
- (void)refreshSoon;
- (void)retryAfterRefresh:(double)seconds;
- (void)fetch;
- (void)applyCatalog:(NSData *)catalog keys:(NSData *)keys raw:(id)raw;
- (void)fetchFailed:(NSString *)problem;
- (void)accountChanged;

- (void)downloadScene:(SGAmbientCatalogScene *)scene;
- (void)downloadSound:(SGAmbientCatalogSound *)sound;
- (void)downloadAll;
- (NSArray<SGAmbientFile *> *)filesOfItem:(id)item;
- (void)downloadItem:(id)item retry:(BOOL)retry;
- (void)enqueueItem:(id)item userAsked:(BOOL)asked;
- (void)enqueueFile:(SGAmbientFile *)file userAsked:(BOOL)asked;
- (void)watchNetwork;

- (NSURLSession *)session;
- (NSArray<SGAmbientJob *> *)jobsInOrder;
- (void)pump;
- (void)pumpOnce;
- (void)start:(SGAmbientJob *)job;
- (void)drop:(SGAmbientJob *)job;
- (void)fail:(SGAmbientJob *)job problem:(NSString *)problem refresh:(BOOL)refresh;
- (void)askLink:(SGAmbientJob *)job;
- (void)transfer:(SGAmbientJob *)job;
- (void)verify:(SGAmbientJob *)job;
- (SGAmbientJob *)jobForTask:(NSURLSessionTask *)task;
- (void)ended:(SGAmbientJob *)job error:(NSError *)error status:(NSInteger)status writeFailed:(BOOL)writeFailed;
- (void)deleteScene:(SGAmbientCatalogScene *)scene;
- (void)deleteSound:(SGAmbientCatalogSound *)sound;
- (void)remove:(SGAmbientFile *)file;
- (void)sweep;
- (BOOL)isKnownItem:(id)item;
@end
