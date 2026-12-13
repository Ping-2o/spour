// Local files: the songs in On My iPhone › Spotify, read from their tags, kept in a library of the mod's
// own and played through Spotify's local file support. The engine is Shared/LocalFiles (SGTags,
// LocalLibrary, LocalImporter); this file holds the keys and the settings rows.
//
// The keys are Chroma's (01-core-dylib.md's Library / local files list). Chroma's own defaults are not
// readable from its binary, so the ones here follow this repo's conventions: the feature is off until
// switched on, and everything under it is on once it is.
#import <Foundation/Foundation.h>

#define SGKeyLocalFiles @"spotifyglass.localfiles"
#define SGKeyLocalFilesLibrary @"spotifyglass.localfiles.library"
#define SGKeyLocalFilesSort @"spotifyglass.localfiles.sort"
#define SGKeyLocalFilesSearch @"spotifyglass.localfiles.search"
#define SGKeyLocalFilesArtwork @"spotifyglass.localfiles.artwork"
#define SGKeyLocalFilesHidden @"spotifyglass.localfiles.hidden"
#define SGKeyLocalFilesExplicit @"spotifyglass.localfiles.explicit"
#define SGKeyLocalFilesApply @"spotifyglass.localfiles.apply"
#define SGKeyLocalFilesOps @"spotifyglass.localfiles.ops"
#define SGKeyLocalFilesDeferred @"spotifyglass.localfiles.deferred"
#define SGKeyLocalFilesDismissed @"spotifyglass.localfiles.dismissed"
#define SGKeyLocalFilesSuggest @"spotifyglass.localfiles.suggest"
#define SGKeyLocalFilesPage @"spotifyglass.localfiles.page"
#define SGKeyLocalFilesAnimatedOffline @"spotifyglass.localfiles.animatedOffline"
#define SGKeyLocalFilesStoresSized @"spotifyglass.localfiles.storesSized"
// The older spelling of the same key, still in the defaults of builds before it lost its capital F.
#define SGKeyLocalFilesStoresSizedWas @"spotifyglass.localFiles.storesSized"
// The library's filter chips, shared with Spotify's own library.
#define SGKeyLibraryFilter @"spotifyglass.library.filter"

// The master switch, and the switches under it: off until the master is on, and each on unless
// switched off.
BOOL SGLocalFilesOn(void);
BOOL SGLocalFilesLibraryOn(void);
BOOL SGLocalFilesSearchOn(void);
BOOL SGLocalFilesArtworkOn(void);
BOOL SGLocalFilesExplicitOn(void);
BOOL SGLocalFilesSuggestOn(void);
BOOL SGLocalFilesOpsOn(void);
BOOL SGLocalFilesDeferredOn(void);
BOOL SGLocalFilesAnimatedOfflineOn(void);
BOOL SGLocalFilesStoresSizedOn(void);
// The order the library lists songs in, as SGLocalSort.
NSInteger SGLocalFilesSort(void);

@class SGModRow, SGModSection, UIViewController;
// The Local files section of Mod Settings, and the page App puts it on.
SGModSection *SGLocalFilesSection(void);
UIViewController *SGLocalFilesSettingsPage(void);
