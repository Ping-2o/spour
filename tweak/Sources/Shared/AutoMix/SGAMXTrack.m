// A Spotify track in AutoMix's terms. Everything here is data Spotify already hands the player;
// nothing is computed. The beats hash and BPM are what make a beat-matched transition possible: with
// either side missing, AutoMix can only ask for an ordinary overlap.
#import "SGAMXAutoMix.h"
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"

@implementation SGAMXTrack

+ (instancetype)trackWithPlayerTrack:(SPTPlayerTrack *)track duration:(double)duration {
    if (!track) return nil;
    SGAMXTrack *result = [self new];
    NSDictionary<NSString *, NSString *> *metadata = track.metadata;
    result->_uri = [SGURIString(track.URI) copy];
    result->_rowID = [metadata[@"row_id"] copy];
    result->_playableURI = [metadata[@"automix.playable_uri"] copy] ?: result->_uri;
    result->_beatsHash = [metadata[@"audio.beats_hash"] copy] ?: [metadata[@"beatsHash"] copy];
    result->_bpm = [metadata[@"bpm"] doubleValue] ?: [metadata[@"fromBPM"] doubleValue];
    result->_itemSpeed = [metadata[@"item.speed"] doubleValue] ?: 1.0;
    if (duration > 0) {
        result->_duration = duration;
    } else {
        // The queue's own metadata carries the length in milliseconds.
        result->_duration = [metadata[@"duration"] doubleValue] / 1000.0;
    }
    return result;
}

- (NSString *)description {
    return [NSString stringWithFormat:@"<%@ %@ %.0f BPM>", self.class, self.uri, self.bpm];
}

@end
