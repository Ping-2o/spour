// Watches the playing/up-next pair and asks the planner about it. The analysis it hands over is
// only what the player knows (the duration); Apple Music's beats, fades and loudness are the next
// stage, and SGAMXAnalysisExtrasForTrack is where they go.
#import "SGAMXAutoMix.h"
#import "SGAutoMixLoader.h"
#import "SGAutoMixWriter.h"
#import "Core/SGCore.h"

// Hook: the extra `musicKit._0` fields from Apple Music's audio-analysis (beats, fades,
// vocalActivity, loudnessCurve, flexAnalysis...). Nil until the ISRC lookup and the MusicKit token
// are ported; a dictionary here is merged into the song JSON as-is.
static NSDictionary *SGAMXAnalysisExtrasForTrack(SGAMXTrack *track) {
    return nil;
}

static NSString *SGAMXAnalysisJSON(SGAMXTrack *track) {
    if (track.duration <= 0) return nil;
    NSMutableDictionary *zero = [NSMutableDictionary dictionaryWithObject:@(track.duration) forKey:@"duration"];
    NSDictionary *extras = SGAMXAnalysisExtrasForTrack(track);
    if (extras) [zero addEntriesFromDictionary:extras];
    NSData *data = [NSJSONSerialization dataWithJSONObject:@{@"musicKit": @{@"_0": zero}} options:0 error:NULL];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
}

@implementation SGAMXTransitionWatcher {
    NSString *_lastPair;
}

- (void)reset {
    _lastPair = nil;
}

// Parity with Chroma's watcher: it is itself a player-state observer, so it reads the pair from
// the state it is handed.
- (void)playerStateDidChange:(SPTPlayerState *)state {
    SPTPlayerTrack *from = state.track;
    id next = state.future.firstObject;
    SPTPlayerTrack *to = [next isKindOfClass:NSClassFromString(@"SPTPlayerTrack")] ? next : nil;
    if (!from || !to) {
        [self reset];
        return;
    }
    [self watchFrom:[SGAMXTrack trackWithPlayerTrack:from duration:state.duration]
                 to:[SGAMXTrack trackWithPlayerTrack:to duration:0]];
}

- (void)watchFrom:(SGAMXTrack *)from to:(SGAMXTrack *)to {
    if (!from || !to) {
        [self reset];
        return;
    }
    NSString *pair = [NSString stringWithFormat:@"%@>%@", from.uri, to.uri];
    if ([pair isEqualToString:_lastPair]) return;
    _lastPair = pair;

    if (!from.beatsHash.length || !to.beatsHash.length) {
        SGLog(@"AutoMix: left to Spotify: native styles need both playable beat hashes");
        return;
    }
    NSString *fromJSON = SGAMXAnalysisJSON(from);
    NSString *toJSON = SGAMXAnalysisJSON(to);
    if (!fromJSON || !toJSON) {
        SGLog(@"AutoMix: left to Spotify: no analysis before List Player decode");
        return;
    }

    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        queue = dispatch_queue_create("spotifyglass.automix", DISPATCH_QUEUE_SERIAL);
    });
    dispatch_async(queue, ^{
        NSString *error = nil;
        NSDictionary *plan = SGAutoMixPlanJSON(fromJSON, toJSON, &error);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (plan) {
                SGLog(@"AutoMix: planned %@ -> %@ (%lu keys)", from.uri, to.uri, (unsigned long)plan.count);
                SGAutoMixWritePlan(plan, from, to);
            } else {
                SGLog(@"AutoMix: not planned: %@", error ?: @"no reason given");
            }
        });
    });
}

@end
