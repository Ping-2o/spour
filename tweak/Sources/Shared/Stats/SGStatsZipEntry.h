// One file listed in a zip's central directory: where its local header is, how it is packed, and
// how big it is packed and unpacked.
#import <Foundation/Foundation.h>

@interface SGStatsZipEntry : NSObject

@property (nonatomic, copy) NSString *name;
@property (nonatomic) uint32_t offset;
@property (nonatomic) uint32_t compressed;
@property (nonatomic) uint32_t size;
@property (nonatomic) uint16_t method;
@property (nonatomic) uint16_t flags;

@end
