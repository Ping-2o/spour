#import "SGStatsDocument.h"
#import <zlib.h>

NSString *const SGStatsOriginRecorded = @"recorded";
NSString *const SGStatsOriginExtended = @"spotify-extended-history";
NSString *const SGStatsOriginAccountData = @"spotify-account-data";
NSString *const SGStatsOriginICloud = @"icloud";
NSString *const SGStatsOriginUnreadable = @"unreadable";

// A zip entry bigger than this is refused rather than unpacked into memory.
static const NSUInteger kMaxEntry = 512 * 1024 * 1024;

static NSString *const kErrorDomain = @"spotifyglass.stats";

static NSError *errorWith(NSString *message) {
    return [NSError errorWithDomain:kErrorDomain code:1 userInfo:@{NSLocalizedDescriptionKey: message}];
}

static uint16_t u16(const uint8_t *bytes) {
    return (uint16_t)(bytes[0] | bytes[1] << 8);
}

static uint32_t u32(const uint8_t *bytes) {
    return (uint32_t)bytes[0] | (uint32_t)bytes[1] << 8 | (uint32_t)bytes[2] << 16 | (uint32_t)bytes[3] << 24;
}

@implementation SGStatsDocument

+ (NSArray<SGStatsDocument *> *)documentsAtURL:(NSURL *)url origin:(NSString *)origin error:(NSError **)error {
    NSFileManager *files = NSFileManager.defaultManager;
    BOOL folder = NO;
    if (![files fileExistsAtPath:url.path isDirectory:&folder]) {
        if (error) *error = errorWith(@"The file could not be found.");
        return @[];
    }
    NSMutableArray<SGStatsDocument *> *documents = [NSMutableArray array];
    if (folder) {
        NSDirectoryEnumerator<NSURL *> *walk = [files enumeratorAtURL:url includingPropertiesForKeys:nil
                                                             options:NSDirectoryEnumerationSkipsHiddenFiles
                                                        errorHandler:^BOOL(NSURL *failed, NSError *problem) {
            return YES;
        }];
        for (NSURL *file in walk) {
            if (![file.pathExtension.lowercaseString isEqualToString:@"json"]) continue;
            SGStatsDocument *document = [SGStatsDocument new];
            document.name = file.lastPathComponent;
            document.origin = origin;
            document.url = file;
            [documents addObject:document];
        }
    } else if ([url.pathExtension.lowercaseString isEqualToString:@"json"]) {
        SGStatsDocument *document = [SGStatsDocument new];
        document.name = url.lastPathComponent;
        document.origin = origin;
        document.url = url;
        [documents addObject:document];
    }
    return documents;
}

+ (NSArray<SGStatsDocument *> *)documentsInArchive:(NSData *)archive name:(NSString *)name origin:(NSString *)origin error:(NSError **)error {
    const uint8_t *bytes = archive.bytes;
    NSUInteger length = archive.length;
    if (length < 22) {
        if (error) *error = errorWith(@"not a readable .zip");
        return @[];
    }
    // The end of central directory record, searched for from the end as a comment may follow it.
    NSInteger end = -1;
    NSInteger lowest = (NSInteger)(length > 65557 ? length - 65557 : 0);
    for (NSInteger at = (NSInteger)length - 22; at >= lowest; at--) {
        if (u32(bytes + at) == 0x06054b50) {
            end = at;
            break;
        }
    }
    if (end < 0) {
        if (error) *error = errorWith(@"not a readable .zip");
        return @[];
    }
    const uint8_t *record = bytes + end;
    NSUInteger count = u16(record + 10);
    uint32_t directorySize = u32(record + 12);
    uint32_t directoryAt = u32(record + 16);
    if ((NSUInteger)directoryAt + directorySize > length) {
        if (error) *error = errorWith(@"a damaged .zip");
        return @[];
    }

    NSMutableArray<SGStatsDocument *> *documents = [NSMutableArray array];
    NSUInteger at = directoryAt;
    for (NSUInteger i = 0; i < count; i++) {
        if (at + 46 > length || u32(bytes + at) != 0x02014b50) {
            if (error) *error = errorWith(@"a damaged .zip");
            return documents;
        }
        const uint8_t *header = bytes + at;
        uint16_t flags = u16(header + 8);
        uint16_t method = u16(header + 10);
        uint32_t compressed = u32(header + 20);
        uint32_t size = u32(header + 24);
        uint16_t nameLength = u16(header + 28);
        uint16_t extraLength = u16(header + 30);
        uint16_t commentLength = u16(header + 32);
        uint32_t offset = u32(header + 42);
        if (at + 46 + nameLength > length) {
            if (error) *error = errorWith(@"a damaged .zip");
            return documents;
        }
        NSString *entryName = [[NSString alloc] initWithBytes:header + 46 length:nameLength encoding:NSUTF8StringEncoding];
        at += 46 + nameLength + extraLength + commentLength;

        if (!entryName.length) continue;
        if ([entryName hasPrefix:@"__MACOSX/"] || [entryName hasSuffix:@"/"]) continue;
        if (![entryName.pathExtension.lowercaseString isEqualToString:@"json"]) continue;

        SGStatsZipEntry *entry = [SGStatsZipEntry new];
        entry.name = entryName.lastPathComponent;
        entry.flags = flags;
        entry.method = method;
        entry.offset = offset;
        entry.compressed = compressed;
        entry.size = size;

        SGStatsDocument *document = [SGStatsDocument new];
        document.name = entry.name;
        document.origin = origin;
        document.archive = archive;
        document.entry = entry;
        [documents addObject:document];
    }
    return documents;
}

- (NSData *)readWithError:(NSError **)error {
    if (!self.entry) {
        NSData *data = [NSData dataWithContentsOfURL:self.url options:NSDataReadingMappedIfSafe error:error];
        return data;
    }
    SGStatsZipEntry *entry = self.entry;
    NSData *archive = self.archive;
    const uint8_t *bytes = archive.bytes;
    NSUInteger length = archive.length;
    if (entry.flags & 1) {
        if (error) *error = errorWith(@"encrypted");
        return nil;
    }
    if (entry.size > kMaxEntry) {
        if (error) *error = errorWith(@"too large to open here. Unzip it in Files and pick the folder instead");
        return nil;
    }
    if ((NSUInteger)entry.offset + 30 > length || u32(bytes + entry.offset) != 0x04034b50) {
        if (error) *error = errorWith(@"a damaged .zip");
        return nil;
    }
    const uint8_t *local = bytes + entry.offset;
    uint16_t nameLength = u16(local + 26);
    uint16_t extraLength = u16(local + 28);
    NSUInteger start = (NSUInteger)entry.offset + 30 + nameLength + extraLength;
    if (start + entry.compressed > length) {
        if (error) *error = errorWith(@"cut short");
        return nil;
    }
    const uint8_t *packed = bytes + start;
    if (entry.method == 0) {
        return [NSData dataWithBytes:packed length:entry.compressed];
    }
    if (entry.method != 8) {
        if (error) *error = errorWith([NSString stringWithFormat:@"packed a way this can't read (%u)", entry.method]);
        return nil;
    }
    NSMutableData *output = [NSMutableData dataWithLength:entry.size];
    if (!output) {
        if (error) *error = errorWith(@"too large to open here. Unzip it in Files and pick the folder instead");
        return nil;
    }
    z_stream stream = {0};
    if (inflateInit2(&stream, -15) != Z_OK) {
        if (error) *error = errorWith(@"a damaged .zip");
        return nil;
    }
    stream.next_in = (Bytef *)packed;
    stream.avail_in = entry.compressed;
    stream.next_out = output.mutableBytes;
    stream.avail_out = (uInt)output.length;
    int result = inflate(&stream, Z_FINISH);
    inflateEnd(&stream);
    if (result != Z_STREAM_END || stream.total_out != entry.size) {
        if (error) *error = errorWith(@"damaged");
        return nil;
    }
    return output;
}

@end
