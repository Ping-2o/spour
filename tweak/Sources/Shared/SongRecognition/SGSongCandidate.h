// One recording Shazam offered for a signature, with where in it the match sits and how far the
// recording's clock and pitch are from the reference. The controller keeps the best few while a
// match is being resolved.
#import <Foundation/Foundation.h>

@interface SGSongCandidate : NSObject
@property (nonatomic, copy) NSString *recording;   // Shazam's identifier of the candidate
@property (nonatomic) double offset;               // seconds into the candidate's song
@property (nonatomic) double timeskew;             // the candidate's clock against the recording's
@property (nonatomic) double frequencyskew;        // cents, for a sped up or slowed copy
@end
