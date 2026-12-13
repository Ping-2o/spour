#import "Core/SGCore.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <zlib.h>
#import "LocalFiles.h"
#import "LocalLibrary.h"
#import "LocalImporter.h"

#pragma mark - SGRLSource

@implementation SGRLSource {
    UIImageView *_icon;
    UILabel *_word;
}

- (instancetype)initWithSymbol:(NSString *)symbol word:(NSString *)word {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;
    _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    _icon.tintColor = UIColor.labelColor;
    _icon.contentMode = UIViewContentModeScaleAspectFit;
    _word = [UILabel new];
    _word.text = word;
    _word.font = [UIFont preferredFontForTextStyle:UIFontTextStyleSubheadline];
    _word.textColor = UIColor.labelColor;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[ _icon, _word ]];
    row.axis = UILayoutConstraintAxisHorizontal;
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 6;
    row.translatesAutoresizingMaskIntoConstraints = NO;
    row.userInteractionEnabled = NO;
    [self addSubview:row];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12],
        [row.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
        [row.topAnchor constraintEqualToAnchor:self.topAnchor constant:6],
        [row.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-6],
    ]];
    [self addTarget:self action:@selector(fire) forControlEvents:UIControlEventTouchUpInside];
    return self;
}

- (void)fire {
    if (self.tapped) self.tapped();
}

// The row of glyph and word plus its 12pt sides, so the header can place it by its own width.
- (CGSize)sizeThatFits:(CGSize)size {
    CGSize word = [_word sizeThatFits:CGSizeMake(size.width, size.height)];
    CGFloat icon = 16;
    CGFloat width = MIN(size.width, word.width + icon + 6 + 24);
    return CGSizeMake(MAX(icon + 24, width), MAX(30, word.height + 12));
}

- (CGSize)intrinsicContentSize {
    return [self sizeThatFits:CGSizeMake(CGFLOAT_MAX, CGFLOAT_MAX)];
}
@end

#pragma mark - zip

// One file of a zip, as the central directory spells it.
@interface SGLocalZipEntry : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic) uint16_t method;
@property (nonatomic) uint64_t compressed;
@property (nonatomic) uint64_t uncompressed;
@property (nonatomic) uint32_t offset;
@end

@implementation SGLocalZipEntry
@end

// The central directory of a zip, from the end record back; nil when it is not a zip.
static NSArray<SGLocalZipEntry *> *SGZipEntries(NSData *data) {
    const uint8_t *b = data.bytes;
    NSUInteger length = data.length;
    if (length < 22) return nil;
    NSUInteger eocd = NSNotFound;
    NSUInteger least = length > 65557 ? length - 65557 : 0;
    for (NSUInteger at = length - 22; at + 4 <= length && at >= least; at--) {
        if (b[at] == 0x50 && b[at + 1] == 0x4b && b[at + 2] == 0x05 && b[at + 3] == 0x06) { eocd = at; break; }
        if (at == least) break;
    }
    if (eocd == NSNotFound || eocd + 22 > length) return nil;
    uint16_t count = b[eocd + 10] | (b[eocd + 11] << 8);
    uint32_t directory = b[eocd + 16] | (b[eocd + 17] << 8) | (b[eocd + 18] << 16) | ((uint32_t)b[eocd + 19] << 24);
    NSMutableArray<SGLocalZipEntry *> *entries = [NSMutableArray array];
    NSUInteger at = directory;
    for (uint16_t i = 0; i < count && at + 46 <= length; i++) {
        if (!(b[at] == 0x50 && b[at + 1] == 0x4b && b[at + 2] == 0x01 && b[at + 3] == 0x02)) break;
        SGLocalZipEntry *entry = [SGLocalZipEntry new];
        entry.method = b[at + 10] | (b[at + 11] << 8);
        entry.compressed = b[at + 20] | (b[at + 21] << 8) | (b[at + 22] << 16) | ((uint32_t)b[at + 23] << 24);
        entry.uncompressed = b[at + 24] | (b[at + 25] << 8) | (b[at + 26] << 16) | ((uint32_t)b[at + 27] << 24);
        uint16_t nameLength = b[at + 28] | (b[at + 29] << 8);
        uint16_t extraLength = b[at + 30] | (b[at + 31] << 8);
        uint16_t commentLength = b[at + 32] | (b[at + 33] << 8);
        entry.offset = b[at + 42] | (b[at + 43] << 8) | (b[at + 44] << 16) | ((uint32_t)b[at + 45] << 24);
        if (at + 46 + nameLength <= length)
            entry.name = [[NSString alloc] initWithBytes:b + at + 46 length:nameLength encoding:NSUTF8StringEncoding];
        if (!entry.name.length)
            entry.name = [[NSString alloc] initWithBytes:b + at + 46 length:nameLength encoding:NSISOLatin1StringEncoding];
        if (entry.name.length && ![entry.name hasSuffix:@"/"]) [entries addObject:entry];
        at += 46 + nameLength + extraLength + commentLength;
    }
    return entries;
}

// The bytes of one entry, inflated when it is deflated (the only methods zips of songs use).
static NSData *SGZipData(NSData *archive, SGLocalZipEntry *entry) {
    const uint8_t *b = archive.bytes;
    NSUInteger at = entry.offset;
    if (at + 30 > archive.length || !(b[at] == 0x50 && b[at + 1] == 0x4b && b[at + 2] == 0x03 && b[at + 3] == 0x04)) return nil;
    uint16_t nameLength = b[at + 26] | (b[at + 27] << 8);
    uint16_t extraLength = b[at + 28] | (b[at + 29] << 8);
    NSUInteger start = at + 30 + nameLength + extraLength;
    if (start + entry.compressed > archive.length) return nil;
    NSData *packed = [archive subdataWithRange:NSMakeRange(start, (NSUInteger)entry.compressed)];
    if (entry.method == 0) return packed;
    if (entry.method != 8) return nil;
    NSMutableData *out = [NSMutableData dataWithLength:(NSUInteger)entry.uncompressed];
    z_stream stream = { 0 };
    if (inflateInit2(&stream, -MAX_WBITS) != Z_OK) return nil;
    stream.next_in = (Bytef *)packed.bytes;
    stream.avail_in = (uInt)packed.length;
    stream.next_out = out.mutableBytes;
    stream.avail_out = (uInt)out.length;
    int status = inflate(&stream, Z_FINISH);
    inflateEnd(&stream);
    if (status != Z_STREAM_END) return nil;
    out.length = stream.total_out;
    return out;
}

#pragma mark - SGRLImporter

@implementation SGRLImporter

- (void)chooseFiles:(BOOL)zip from:(UIViewController *)host {
    self.zip = zip;
    self.host = host;
    NSMutableArray<UTType *> *types = [NSMutableArray arrayWithObject:UTTypeAudio];
    if (zip) [types addObject:UTTypeZIP];
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:types asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    [host presentViewController:picker animated:YES completion:nil];
}

- (void)chooseFolderFrom:(UIViewController *)host {
    self.host = host;
    UIDocumentPickerViewController *picker = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[ UTTypeFolder ] asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    [host presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    [self importURLs:urls done:^(NSInteger imported, NSString *problem) {
        if (problem.length) SGLog(@"local files: %@", problem);
    }];
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
}

- (NSString *)destinationPath {
    NSString *root = SGLocalRootPath();
    NSString *relative = self.destination ?: @"";
    // A destination is a folder name under Documents; a path with .. in it is not one.
    if ([relative containsString:@".."] || [relative hasPrefix:@"/"]) relative = @"";
    return relative.length ? [root stringByAppendingPathComponent:relative] : root;
}

// A name that is free in `folder`: the file's own, else "name 2.ext", "name 3.ext"... (Chroma's
// "%@ %lu.%@"). A folder gets the same without an extension.
- (NSURL *)freeURLFor:(NSString *)name in:(NSURL *)folder {
    NSString *base = name.stringByDeletingPathExtension;
    NSString *extension = name.pathExtension;
    NSURL *candidate = [folder URLByAppendingPathComponent:name];
    NSUInteger n = 2;
    while ([NSFileManager.defaultManager fileExistsAtPath:candidate.path]) {
        NSString *next = extension.length ? [NSString stringWithFormat:@"%@ %lu.%@", base, (unsigned long)n, extension]
                                          : [NSString stringWithFormat:@"%@ %lu", base, (unsigned long)n];
        candidate = [folder URLByAppendingPathComponent:next];
        n++;
    }
    return candidate;
}

- (void)importURLs:(NSArray<NSURL *> *)urls done:(void (^)(NSInteger, NSString *))done {
    void (^finished)(NSInteger, NSString *) = ^(NSInteger imported, NSString *problem) {
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(imported, problem); });
    };
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSFileManager *manager = NSFileManager.defaultManager;
        NSURL *destination = [NSURL fileURLWithPath:[self destinationPath] isDirectory:YES];
        if (![manager createDirectoryAtURL:destination withIntermediateDirectories:YES attributes:nil error:NULL]) {
            finished(0, @"That name can't be used for a folder.");
            return;
        }
        NSInteger imported = 0;
        NSString *problem = nil;
        for (NSURL *url in urls) {
            BOOL scoped = [url startAccessingSecurityScopedResource];
            BOOL directory = NO;
            [manager fileExistsAtPath:url.path isDirectory:&directory];
            if (directory) {
                NSURL *target = [self freeURLFor:url.lastPathComponent in:destination];
                NSError *error = nil;
                if ([manager copyItemAtURL:url toURL:target error:&error]) imported++;
                else problem = @"That folder is not there.";
            } else if ([url.pathExtension.lowercaseString isEqualToString:@"zip"]) {
                NSData *archive = [NSData dataWithContentsOfURL:url];
                NSArray<SGLocalZipEntry *> *entries = archive.length ? SGZipEntries(archive) : nil;
                if (!entries) {
                    problem = @"The zip can't be read.";
                } else {
                    for (SGLocalZipEntry *entry in entries) {
                        if ([entry.name containsString:@".."] || [entry.name hasPrefix:@"/"]) continue;
                        if (!SGLocalAudioFile(entry.name) && ![entry.name.pathExtension.lowercaseString isEqualToString:@"jpg"] &&
                            ![entry.name.pathExtension.lowercaseString isEqualToString:@"jpeg"] &&
                            ![entry.name.pathExtension.lowercaseString isEqualToString:@"png"] && entry.name.pathExtension.length)
                            continue;
                        NSData *content = SGZipData(archive, entry);
                        if (!content.length) { problem = @"A file in the zip can't be read."; continue; }
                        NSURL *target = [self freeURLFor:entry.name.lastPathComponent in:
                                         [destination URLByAppendingPathComponent:entry.name.stringByDeletingLastPathComponent isDirectory:YES]];
                        [manager createDirectoryAtURL:target.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL];
                        if ([content writeToURL:target atomically:YES]) {
                            if (SGLocalAudioFile(target.path)) imported++;
                        } else {
                            problem = @"The file couldn't be written.";
                        }
                    }
                }
            } else if (SGLocalAudioFile(url.path)) {
                NSURL *target = [self freeURLFor:url.lastPathComponent in:destination];
                NSError *error = nil;
                if ([manager copyItemAtURL:url toURL:target error:&error]) imported++;
                else problem = @"The file couldn't be written.";
            } else {
                problem = [NSString stringWithFormat:@"%@ isn't an audio file.", url.lastPathComponent];
            }
            if (scoped) [url stopAccessingSecurityScopedResource];
        }
        if (imported) [[SGLocalLibrary shared] reload:nil];
        finished(imported, problem);
    });
}
@end
