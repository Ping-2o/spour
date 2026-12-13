// Cover art for a local song: the picture in its tags, or the cover image beside it in its folder,
// made into a thumbnail once and kept in spoti.pw/LocalFiles/Thumbs (Chroma's own folder name). The
// parsing is SGTags'; this is the image side.
#import <UIKit/UIKit.h>
#import "LocalLibrary.h"

// The cover image file of a folder (cover/folder/front/album.jpg, .jpeg or .png), or nil.
NSURL *SGLocalFolderCover(NSString *folder);
// The song's artwork bytes, from its tag or its folder; nil when it has none. Cached in memory.
NSData *SGLocalCoverData(SGLocalSong *song);
// The artwork as an image no larger than `size` (a square is assumed), thumbnailed on disk. Nil when
// there is none. Safe to ask for off the main thread.
UIImage *SGLocalCoverImage(SGLocalSong *song, CGSize size);
// Throws the on-disk thumbnails away, after a tag write or a cover change.
void SGLocalClearThumbs(void);
