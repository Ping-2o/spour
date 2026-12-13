#import "SGStatsArtwork.h"
#import "SGStatsItem.h"
#import "Stats.h"
#import "Core/SGPrefs.h"

static NSCache<NSString *, UIImage *> *sg_covers;

static NSURL *coverFolder(void) {
    NSURL *caches = [NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject;
    return [[caches URLByAppendingPathComponent:@"spotifyglass-stats" isDirectory:YES] URLByAppendingPathComponent:@"covers" isDirectory:YES];
}

static NSURL *coverFile(NSString *address) {
    NSString *name = [NSString stringWithFormat:@"%lx", (unsigned long)address.hash];
    return [coverFolder() URLByAppendingPathComponent:name];
}

static BOOL isPictureAddress(NSString *address) {
    NSString *lower = address.lowercaseString;
    return [lower hasPrefix:@"http://"] || [lower hasPrefix:@"https://"] || [lower hasPrefix:@"file://"] ||
           [lower hasSuffix:@".jpg"] || [lower hasSuffix:@".jpeg"] || [lower hasSuffix:@".png"] || [lower hasSuffix:@".webp"];
}

void SGStatsCoverRemember(NSString *address, UIImage *image) {
    if (!address.length || !image) return;
    if (!sg_covers) sg_covers = [NSCache new];
    [sg_covers setObject:image forKey:address];
    NSURL *file = coverFile(address);
    [NSFileManager.defaultManager createDirectoryAtURL:file.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    NSData *data = UIImageJPEGRepresentation(image, 0.9);
    [data writeToURL:file atomically:YES];
}

void SGStatsCover(NSString *address, void (^loaded)(UIImage *)) {
    if (!address.length) { if (loaded) loaded(nil); return; }
    if (!sg_covers) sg_covers = [NSCache new];
    UIImage *memory = [sg_covers objectForKey:address];
    if (memory) { if (loaded) loaded(memory); return; }

    UIImage *disk = [UIImage imageWithContentsOfFile:coverFile(address).path];
    if (disk) {
        [sg_covers setObject:disk forKey:address];
        if (loaded) loaded(disk);
        return;
    }
    if (!isPictureAddress(address)) { if (loaded) loaded(nil); return; }

    NSURL *url = [address hasPrefix:@"http"] ? [NSURL URLWithString:address] : [NSURL fileURLWithPath:address.stringByExpandingTildeInPath];
    if (!url) { if (loaded) loaded(nil); return; }
    [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        UIImage *image = data ? [UIImage imageWithData:data] : nil;
        if (image) SGStatsCoverRemember(address, image);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (image) [NSNotificationCenter.defaultCenter postNotificationName:SGStatsCoversDidChangeNotification object:nil];
            if (loaded) loaded(image);
        });
    }] resume];
}

@implementation SGStatsArtwork

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.contentMode = UIViewContentModeScaleAspectFill;
        self.clipsToBounds = YES;
        self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
        self.tintColor = [UIColor colorWithWhite:1 alpha:0.5];
        self.image = [UIImage systemImageNamed:@"music.note"];
    }
    return self;
}

- (void)showItem:(SGStatsItem *)item side:(CGFloat)side {
    self.layer.cornerRadius = side > 0 ? side : 0;
    [self showAddress:item.artwork side:side];
}

- (void)showAddress:(NSString *)address side:(CGFloat)side {
    self.layer.cornerRadius = side > 0 ? side : 0;
    if (address.length) [NSUserDefaults.standardUserDefaults setObject:address forKey:SGKeyStatsLastCover];
    __weak SGStatsArtwork *weak = self;
    SGStatsCover(address, ^(UIImage *image) {
        if (image) weak.image = image;
    });
}

@end
