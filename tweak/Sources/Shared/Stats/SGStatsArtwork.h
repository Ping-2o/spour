// A cover of a stats item: the artwork URL it carries, fetched once and kept in memory and on disk
// under Caches/spotifyglass-stats, with a note glyph until it arrives. An address that is not a
// picture URL (a track URI, say) is left as the glyph rather than asked for.
#import <UIKit/UIKit.h>

@class SGStatsItem;

@interface SGStatsArtwork : UIImageView

// The item's artwork, rounded by side (0 keeps the image square).
- (void)showItem:(SGStatsItem *)item side:(CGFloat)side;
// An address: an http(s) picture URL or a file path.
- (void)showAddress:(NSString *)address side:(CGFloat)side;

@end

// The cover at an address, from memory, from disk, or fetched; `loaded` runs on the main thread.
void SGStatsCover(NSString *address, void (^loaded)(UIImage *image));
// A fetched cover is filed under the address it came from.
void SGStatsCoverRemember(NSString *address, UIImage *image);
