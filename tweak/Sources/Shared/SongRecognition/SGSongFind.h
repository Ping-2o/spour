// One song the mod looked for: what Shazam said, what Spotify had, when it was heard, and where the
// recording of that try lives on this iPhone. The history list and the previous finds page are
// lists of these, and the plist is what is written to disk.
#import <UIKit/UIKit.h>

@interface SGSongFind : NSObject
@property (nonatomic, copy) NSString *identifier;   // a UUID, and the recording's file name
@property (nonatomic, strong) NSDate *date;
@property (nonatomic) BOOL found;                   // NO when the try ended without a match
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *spotifyTrack;   // spotify:track:... when Spotify has it
@property (nonatomic, copy) NSString *spotifyAlbum;
@property (nonatomic) double matchedAt;   // seconds into the recording the match was made at
@property (nonatomic) double listened;    // how long the microphone listened
@property (nonatomic) double seconds;     // the recording's length
@property (nonatomic, copy) NSArray<NSNumber *> *levels;   // 0...1 peaks, one per half second

// The recording on this iPhone; the file may be gone when recordings were not saved.
- (NSURL *)audioURL;
// The cover Spotify's image URL was saved as, nil when none was.
- (UIImage *)cover;
// Everything but the audio and the cover, for the finds list on disk.
- (NSDictionary *)plist;
+ (instancetype)findFrom:(NSDictionary *)plist;
@end
