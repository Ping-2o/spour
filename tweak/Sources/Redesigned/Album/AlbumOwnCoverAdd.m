// Album redesign: adding a cover of your own (AlbumOwnCoverAdd.h).
#import "AlbumOwnCoverAdd.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"

// The three Kit types this flow uses, declared here rather than imported: SGRCoverKit.h declares the
// C function SGROwnCoverAdd, which cannot share a translation unit with this class. The declarations
// are the Kit's own (SGOwnCoverSource : NSObject, SGRCoverEditor : UIViewController), cut to the
// members used here.
@interface SGOwnCoverSource : NSObject
+ (instancetype)sourceAt:(NSURL *)url refusal:(NSInteger *)refusal;
@end
@interface SGRCoverEditor : UIViewController
- (instancetype)initWithSource:(SGOwnCoverSource *)source slot:(NSString *)slot done:(void (^)(id media))done;
@end

@implementation SGROwnCoverAdd

- (void)start {
    UIViewController *top = SGTopController();
    if (!top) return;
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Add a Cover" message:nil
                                                             preferredStyle:UIAlertControllerStyleActionSheet];
    __weak SGROwnCoverAdd *weakSelf = self;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Choose Photo" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf choosePhoto];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Choose File" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        [weakSelf chooseFile];
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    if (sheet.popoverPresentationController) {
        sheet.popoverPresentationController.sourceView = top.view;
        sheet.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(top.view.bounds), CGRectGetMidY(top.view.bounds), 1, 1);
    }
    self.sheet = sheet;
    [top presentViewController:sheet animated:YES completion:nil];
}

- (void)choosePhoto {
    PHPickerConfiguration *configuration = [[PHPickerConfiguration alloc] init];
    configuration.filter = [PHPickerFilter anyFilterMatchingSubfilters:@[[PHPickerFilter imagesFilter], [PHPickerFilter videosFilter]]];
    configuration.selectionLimit = 1;
    PHPickerViewController *picker = [[PHPickerViewController alloc] initWithConfiguration:configuration];
    picker.delegate = self;
    self.sheet = picker;
    UIViewController *top = SGTopController();
    if (top) [top presentViewController:picker animated:YES completion:nil];
}

- (void)chooseFile {
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeImage, UTTypeMovie] asCopy:YES];
    picker.delegate = self;
    picker.allowsMultipleSelection = NO;
    self.sheet = picker;
    UIViewController *top = SGTopController();
    if (top) [top presentViewController:picker animated:YES completion:nil];
}

- (void)picker:(PHPickerViewController *)picker didFinishPicking:(NSArray<PHPickerResult *> *)results {
    [picker dismissViewControllerAnimated:YES completion:nil];
    PHPickerResult *result = results.firstObject;
    if (result) [self loadImageFrom:result.itemProvider];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    [controller dismissViewControllerAnimated:YES completion:nil];
    if (urls.firstObject) [self received:urls.firstObject from:@"file"];
}

// A photo is an image or a movie: an image is asked for as a UIImage, a movie as a file (the provider's
// file is deleted when the handler returns, so it is copied out first).
- (void)loadImageFrom:(id)provider {
    if (![provider isKindOfClass:NSItemProvider.class]) return;
    NSItemProvider *item = provider;
    if ([item canLoadObjectOfClass:UIImage.class]) {
        __weak SGROwnCoverAdd *weakSelf = self;
        [item loadObjectOfClass:UIImage.class completionHandler:^(id<NSItemProviderReading> object, NSError *error) {
            if (![object isKindOfClass:UIImage.class]) return;
            dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf keep:object]; });
        }];
        return;
    }
    for (NSString *type in @[UTTypeImage.identifier, UTTypeMovie.identifier]) {
        if (![item hasItemConformingToTypeIdentifier:type]) continue;
        __weak SGROwnCoverAdd *weakSelf = self;
        [item loadFileRepresentationForTypeIdentifier:type completionHandler:^(NSURL *url, NSError *error) {
            if (!url) return;
            NSURL *kept = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:url.lastPathComponent]];
            NSFileManager *files = NSFileManager.defaultManager;
            [files removeItemAtURL:kept error:NULL];
            [files copyItemAtURL:url toURL:kept error:NULL];
            dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf keep:kept]; });
        }];
        return;
    }
}

- (void)received:(id)thing from:(NSString *)where {
    SGLog(@"redesign album: cover picked from %@ (%@)", where, NSStringFromClass([thing class]));
    [self keep:thing];
}

- (void)keep:(id)thing {
    NSURL *url = nil;
    if ([thing isKindOfClass:NSURL.class]) url = thing;
    else if ([thing isKindOfClass:UIImage.class]) url = [self writeImage:thing];
    if (!url) return;
    NSInteger refusal = 0;
    SGOwnCoverSource *source = [SGOwnCoverSource sourceAt:url refusal:&refusal];
    if (!source) {
        SGLog(@"redesign album: the cover could not be read (%ld)", (long)refusal);
        return;
    }
    [self edit:source];
}

- (NSURL *)writeImage:(UIImage *)image {
    NSData *data = UIImagePNGRepresentation(image);
    if (!data) return nil;
    NSString *name = [NSString stringWithFormat:@"cover-%@.png", NSUUID.UUID.UUIDString];
    NSURL *url = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:name]];
    return [data writeToURL:url atomically:YES] ? url : nil;
}

- (void)edit:(SGOwnCoverSource *)source {
    __weak SGROwnCoverAdd *weakSelf = self;
    [self whenUncovered:^{
        SGROwnCoverAdd *owner = weakSelf;
        UIViewController *top = SGTopController();
        if (!owner || !top) return;
        SGRCoverEditor *editor = [[SGRCoverEditor alloc] initWithSource:source slot:owner.slot done:^(id media) {
            SGROwnCoverAdd *strong = weakSelf;
            if (strong.choose) strong.choose(media);
        }];
        [top presentViewController:editor animated:YES completion:nil];
    } tries:20];
}

- (void)whenUncovered:(void (^)(void))block tries:(NSUInteger)tries {
    if (!self.sheet.presentingViewController || tries == 0) {
        if (block) block();
        return;
    }
    __weak SGROwnCoverAdd *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf whenUncovered:block tries:tries - 1];
    });
}

@end
