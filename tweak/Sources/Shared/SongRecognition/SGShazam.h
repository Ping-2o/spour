// Shazam's discovery service, the one Chroma 1.3.0 asks (the URL and the user agent are its own
// strings): a Shazam signature is posted to amp.shazam.com and the JSON answer is read into an
// SGSongMatch. The signature itself comes from ShazamKit's SHSignatureGenerator
// (SGSongListener), since the fingerprinting algorithm is not something strings can show.
#import <Foundation/Foundation.h>

@class SGSongMatch;
// match nil and problem a sentence when there is nothing to show.
typedef void (^SGShazamAnswer)(SGSongMatch *match, NSString *problem);

@interface SGShazam : NSObject
+ (instancetype)shared;
// `signature` is SHSignature.dataRepresentation, `seconds` its length, `at` where it began in the
// recording. Only one ask runs at a time; a second cancels the first.
- (void)tagSignature:(NSData *)signature seconds:(double)seconds at:(double)at done:(SGShazamAnswer)done;
// Looks a Shazam track key up again, for its album and cover.
- (void)trackForKey:(NSString *)key done:(SGShazamAnswer)done;
- (void)cancel;
@end
