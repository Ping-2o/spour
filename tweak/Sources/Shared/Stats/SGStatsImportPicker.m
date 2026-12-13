#import "SGStatsImportPicker.h"
#import "SGStatsDocument.h"
#import "Stats.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static SGStatsImportPicker *sg_picker;

@implementation SGStatsImportPicker

+ (instancetype)presentFrom:(UIViewController *)host copies:(BOOL)copies picked:(void (^)(NSArray<SGStatsDocument *> *))picked {
    SGStatsImportPicker *picker = [SGStatsImportPicker new];
    picker.copies = copies;
    picker.picked = picked;
    sg_picker = picker;

    UIDocumentPickerViewController *files = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[ UTTypeJSON, UTTypeZIP, UTTypeFolder ]
                                                                                                      asCopy:copies];
    files.delegate = picker;
    files.allowsMultipleSelection = YES;
    [host presentViewController:files animated:YES completion:nil];
    return picker;
}

// The file is read from a copy when Files did not make one, so nothing depends on the security
// scope staying open.
- (NSURL *)copiedURLFor:(NSURL *)url {
    NSURL *folder = [[NSURL fileURLWithPath:NSTemporaryDirectory()] URLByAppendingPathComponent:@"spotifyglass-stats" isDirectory:YES];
    NSURL *destination = [folder URLByAppendingPathComponent:url.lastPathComponent];
    [NSFileManager.defaultManager removeItemAtURL:destination error:nil];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    if (![NSFileManager.defaultManager copyItemAtURL:url toURL:destination error:nil]) return nil;
    return destination;
}

- (NSString *)originOf:(NSURL *)url {
    NSString *name = url.lastPathComponent.lowercaseString;
    if ([name hasPrefix:@"spotipw-listening-history"]) return SGStatsOriginRecorded;
    if ([name containsString:@"streaming_history"] || [name containsString:@"streaminghistory"]) return SGStatsOriginExtended;
    if ([name containsString:@"my_spotify_data"] || [name containsString:@"spotify account data"]) return SGStatsOriginAccountData;
    if ([url.path containsString:@"Mobile Documents"] || [url.path containsString:@"CloudDocs"]) return SGStatsOriginICloud;
    return SGStatsOriginAccountData;
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSMutableArray<SGStatsDocument *> *documents = [NSMutableArray array];
    for (NSURL *picked in urls) {
        BOOL scoped = [picked startAccessingSecurityScopedResource];
        NSURL *url = self.copies ? picked : ([self copiedURLFor:picked] ?: picked);
        NSString *origin = [self originOf:url];
        NSError *problem = nil;

        BOOL folder = NO;
        [NSFileManager.defaultManager fileExistsAtPath:url.path isDirectory:&folder];
        if (!folder && [url.pathExtension.lowercaseString isEqualToString:@"zip"]) {
            NSData *archive = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:&problem];
            if (archive) [documents addObjectsFromArray:[SGStatsDocument documentsInArchive:archive name:url.lastPathComponent origin:origin error:&problem]];
        } else {
            [documents addObjectsFromArray:[SGStatsDocument documentsAtURL:url origin:origin error:&problem]];
        }
        if (scoped) [picked stopAccessingSecurityScopedResource];
    }
    void (^picked)(NSArray<SGStatsDocument *> *) = self.picked;
    sg_picker = nil;
    if (picked) picked(documents);
}

- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
    void (^picked)(NSArray<SGStatsDocument *> *) = self.picked;
    sg_picker = nil;
    if (picked) picked(@[]);
}

@end
