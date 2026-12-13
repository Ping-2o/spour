// Getting songs onto the phone: the Files app's picker for songs, folders and zips, copied into
// On My iPhone › Spotify (Documents), and the source buttons the local files page draws.
//
// Chroma's SGRLImporter is a UIDocumentPickerDelegate with a destination, a host and a zip switch
// (01-core-dylib-members.md); its zips are the "Import Spotify data" ones its strings name. The zip
// reader here follows the published PKZIP layout, inflating with zlib (the tweak links libz).
#import <UIKit/UIKit.h>

// A button of the local files page: an SF Symbol and a word, and what tapping it runs.
@interface SGRLSource : UIControl
@property (nonatomic, copy) void (^tapped)(void);
- (instancetype)initWithSymbol:(NSString *)symbol word:(NSString *)word;
- (void)fire;
@end

// Copies what the picker returns into `destination`, a folder relative to Documents (empty is the root
// itself), unpacking zips and naming a copied file apart when its name is taken.
@interface SGRLImporter : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) NSString *destination;
@property (nonatomic, weak) UIViewController *host;
@property (nonatomic) BOOL zip;   // whether the picker offers zips as well as songs

// The picker for songs (and zips when `zip`), or for one folder, presented from `host`.
- (void)chooseFiles:(BOOL)zip from:(UIViewController *)host;
- (void)chooseFolderFrom:(UIViewController *)host;
// What the picker picked, or files dropped on the page: `done` is called on the main queue with how
// many came in and, when something failed, why.
- (void)importURLs:(NSArray<NSURL *> *)urls done:(void (^)(NSInteger imported, NSString *problem))done;
@end
