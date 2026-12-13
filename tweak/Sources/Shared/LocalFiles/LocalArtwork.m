#import "Core/SGCore.h"
#import "SGTags.h"
#import "LocalLibrary.h"
#import "LocalArtwork.h"

// Covers are read once per file and kept in memory; thumbnails are kept on disk under Thumbs, named
// after the file, its size and date, and the size asked for, so a changed file is a new name.

static NSCache<NSString *, NSData *> *sg_coverData;
static NSCache<NSString *, UIImage *> *sg_covers;
// NSCache refuses nil, so a miss is kept as this sentinel.
static UIImage *sg_noCover;
static NSString *const kCoverNames[] = { @"cover", @"folder", @"front", @"album", @"AlbumArt" };
static NSString *const kCoverExtensions[] = { @"jpg", @"jpeg", @"png" };

static void SGLocalCaches(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sg_coverData = [NSCache new];
        sg_coverData.countLimit = 64;
        sg_covers = [NSCache new];
        sg_covers.countLimit = 256;
        sg_noCover = [UIImage new];
    });
}

NSURL *SGLocalFolderCover(NSString *folder) {
    if (!folder.length) return nil;
    NSFileManager *manager = NSFileManager.defaultManager;
    for (size_t i = 0; i < sizeof(kCoverNames) / sizeof(kCoverNames[0]); i++) {
        for (size_t j = 0; j < sizeof(kCoverExtensions) / sizeof(kCoverExtensions[0]); j++) {
            NSString *name = [NSString stringWithFormat:@"%@.%@", kCoverNames[i], kCoverExtensions[j]];
            NSString *path = [folder stringByAppendingPathComponent:name];
            if ([manager fileExistsAtPath:path]) return [NSURL fileURLWithPath:path];
        }
    }
    return nil;
}

NSData *SGLocalCoverData(SGLocalSong *song) {
    SGLocalCaches();
    NSString *key = song.file.path;
    if (!key.length) return nil;
    NSData *cached = [sg_coverData objectForKey:key];
    if (cached) return cached.length ? cached : nil;
    NSData *cover = nil;
    if (song.hasCover) cover = [SGLocalTags tagsForFile:song.file].cover;
    if (!cover.length) {
        NSURL *folderCover = SGLocalFolderCover(song.file.URLByDeletingLastPathComponent.path);
        if (folderCover) cover = [NSData dataWithContentsOfURL:folderCover];
    }
    [sg_coverData setObject:cover ?: [NSData data] forKey:key];
    return cover.length ? cover : nil;
}

static NSString *SGLocalThumbName(SGLocalSong *song, CGSize size) {
    NSDictionary *values = [song.file resourceValuesForKeys:@[ NSURLFileSizeKey, NSURLContentModificationDateKey ] error:NULL];
    NSString *base = [song.file.lastPathComponent stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
    return [NSString stringWithFormat:@"%@-%llu-%.0f-%ldx%ld.jpg", base,
            [values[NSURLFileSizeKey] unsignedLongLongValue],
            [values[NSURLContentModificationDateKey] timeIntervalSince1970],
            (long)size.width, (long)size.height];
}

UIImage *SGLocalCoverImage(SGLocalSong *song, CGSize size) {
    SGLocalCaches();
    NSString *thumbName = SGLocalThumbName(song, size);
    UIImage *cached = [sg_covers objectForKey:thumbName];
    if (cached) return cached == sg_noCover ? nil : cached;
    NSString *thumbPath = [SGLocalThumbsPath() stringByAppendingPathComponent:thumbName];
    UIImage *image = [UIImage imageWithContentsOfFile:thumbPath];
    if (!image) {
        NSData *data = SGLocalCoverData(song);
        UIImage *full = data.length ? [UIImage imageWithData:data] : nil;
        if (full) {
            CGSize box = size;
            if (!box.width || !box.height) {
                CGFloat side = MIN(full.size.width, full.size.height);
                box = CGSizeMake(side, side);
            }
            CGFloat scale = MIN(box.width / MAX(full.size.width, 1), box.height / MAX(full.size.height, 1));
            CGSize drawn = CGSizeMake(MAX(1, full.size.width * scale), MAX(1, full.size.height * scale));
            UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
            format.opaque = NO;
            UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:box format:format];
            image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
                [full drawInRect:CGRectMake((box.width - drawn.width) / 2, (box.height - drawn.height) / 2, drawn.width, drawn.height)];
            }];
            if (image) {
                [NSFileManager.defaultManager createDirectoryAtPath:SGLocalThumbsPath() withIntermediateDirectories:YES attributes:nil error:NULL];
                [UIImageJPEGRepresentation(image, 0.85) writeToFile:thumbPath atomically:YES];
            }
        }
    }
    [sg_covers setObject:image ?: sg_noCover forKey:thumbName];
    return image;
}

void SGLocalClearThumbs(void) {
    [[NSFileManager defaultManager] removeItemAtPath:SGLocalThumbsPath() error:NULL];
    [sg_covers removeAllObjects];
    [sg_coverData removeAllObjects];
}
