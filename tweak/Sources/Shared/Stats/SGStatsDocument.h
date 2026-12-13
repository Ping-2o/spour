// Where a history file to import came from: a JSON file on disk, or one entry inside a zip the
// Files app left packed. Reading it gives the JSON bytes, unpacked when the zip entry is deflated.
#import <Foundation/Foundation.h>
#import "SGStatsZipEntry.h"

extern NSString *const SGStatsOriginRecorded;      // the mod's own export
extern NSString *const SGStatsOriginExtended;      // Spotify's Extended streaming history
extern NSString *const SGStatsOriginAccountData;   // Spotify's account data export
extern NSString *const SGStatsOriginICloud;        // a file picked from iCloud
extern NSString *const SGStatsOriginUnreadable;    // a file that would not open

@interface SGStatsDocument : NSObject

@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *origin;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) NSData *archive;
@property (nonatomic, strong) SGStatsZipEntry *entry;

// The JSON files under a folder, or the one file at a URL.
+ (NSArray<SGStatsDocument *> *)documentsAtURL:(NSURL *)url origin:(NSString *)origin error:(NSError **)error;
// The JSON entries of a zip, skipping __MACOSX.
+ (NSArray<SGStatsDocument *> *)documentsInArchive:(NSData *)archive name:(NSString *)name origin:(NSString *)origin error:(NSError **)error;

// The document's JSON bytes.
- (NSData *)readWithError:(NSError **)error;

@end
