// What Shazam answered about the song around the phone, and what Spotify has for it: the display
// fields, the identifiers, where in the song the recording matched, and every candidate Shazam
// offered, best first.
#import <Foundation/Foundation.h>

@interface SGSongMatch : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *isrc;
@property (nonatomic, copy) NSString *appleMusicID;
@property (nonatomic, strong) NSURL *cover;
@property (nonatomic) double offset;        // seconds into the song the recording matched at
@property (nonatomic) double sampleStart;   // when the matched sample began, in the recording's clock
@property (nonatomic, copy) NSString *songKey;
@property (nonatomic, copy) NSArray *candidates;
@property (nonatomic, copy) NSString *spotifyTrack;
@property (nonatomic, copy) NSString *spotifyAlbum;
@property (nonatomic, copy) NSString *spotifyAlbumName;
@property (nonatomic) NSInteger durationMs;

// Where the song is now, on the recording's clock: the matched offset plus the time since the
// sample was taken. What the lyrics follow.
- (double)livePosition;
@end
