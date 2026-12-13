// The Files picker behind Import: it takes Spotify's Extended streaming history as a zip or the
// folder Files unzips it to, and the mod's own export, and hands the importer one SGStatsDocument
// per JSON file. A picked file that is not copied is copied here first, so the import still reads
// it after Files closes the security-scoped access.
#import <UIKit/UIKit.h>

@class SGStatsDocument;

@interface SGStatsImportPicker : NSObject <UIDocumentPickerDelegate>

@property (nonatomic) BOOL copies;
@property (nonatomic, copy) void (^picked)(NSArray<SGStatsDocument *> *documents);

// Presents the picker over host and keeps itself alive until the picker closes.
+ (instancetype)presentFrom:(UIViewController *)host copies:(BOOL)copies picked:(void (^)(NSArray<SGStatsDocument *> *documents))picked;

@end
