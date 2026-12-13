// Web player: what the page may browse, kept as references. A reference is a short string the page
// uses for a playlist, an album or an artist ("p:37i9dQ…", "a:…", "r:…"); the library maps it to the
// Spotify id and back, keeps the names, and holds the favourites, the collections and the list the
// page made by itself. The page sends it in the "library" message of WebPlayerJS.h.
//
// Recovered from Chroma's SGWebLibrary: refs, idOfRef, refOfID, nameOfRef, favourites, collections,
// automatic, +libraryWithMost:, -refsOf:, -refsFrom:.
//
// Threading: main thread only.
#import <Foundation/Foundation.h>

@interface SGWebLibrary : NSObject
@property (nonatomic, strong) NSMutableArray<NSString *> *refs;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *idOfRef;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *refOfID;
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSString *> *nameOfRef;
@property (nonatomic, strong) NSMutableSet<NSString *> *favourites;
@property (nonatomic, strong) NSMutableArray<NSString *> *collections;
@property (nonatomic, strong) NSMutableArray<NSString *> *automatic;

+ (instancetype)libraryWithMost:(NSUInteger)most;

// The refs of one entry the page sent: a string, or a dictionary with "ref"/"id" or an array of them.
- (NSArray<NSString *> *)refsOf:(id)entry;
// Adds the refs of `entry`, making ids for the ones without, and returns them.
- (NSArray<NSString *> *)refsFrom:(id)entry;

- (NSString *)idOfRef:(NSString *)ref;
- (NSString *)refForID:(NSString *)identifier;
- (NSString *)nameOfRef:(NSString *)ref;
- (void)setName:(NSString *)name forRef:(NSString *)ref;
- (void)take:(NSDictionary *)values;   // a "library" payload
- (NSDictionary *)values;
@end
