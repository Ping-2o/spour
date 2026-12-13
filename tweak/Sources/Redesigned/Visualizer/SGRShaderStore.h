// The shader store's entry page: the favourites, the recent and each collection, opening the picker
// on them. The full Workshop (browsing, downloading and previews from chroma.pw) is not here yet;
// this is the part that works from what the settings have kept.
#import "Settings/SGModPage.h"

// The remote Workshop's half. spour has no chroma.pw backend, so nothing is set and the store shows
// only what the settings have kept; a server object plugged in here would answer these. It is a
// hook, not a download: the store lists what it returns and hands a shader to it when asked.
@protocol SGRShaderStoreServer <NSObject>
- (void)fetchShadersForQuery:(NSString *)query page:(NSInteger)page
                        done:(void (^)(NSArray<NSDictionary *> *shaders, NSString *error))done;
- (void)downloadShader:(NSString *)identifier done:(void (^)(BOOL ok, NSString *note))done;
@end

@interface SGRShaderStore : SGModPage
// The Workshop server, nil until something plugs one in.
+ (id<SGRShaderStoreServer>)server;
+ (void)setServer:(id<SGRShaderStoreServer>)server;
- (instancetype)init;
- (instancetype)initOnMine:(BOOL)mine;
- (void)setStartingQuery:(NSString *)query;
@end
