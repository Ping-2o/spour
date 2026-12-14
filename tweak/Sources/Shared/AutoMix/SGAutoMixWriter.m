// Turns SonicKit's Transition JSON into the keys Spotify's AutoMix engine reads, and hands them on.
//
// The translation is the bridge Chroma owns: Apple's planner decides the mix (song time ranges,
// automations, playback states) and this file only renames that answer into Spotify's vocabulary
// (automix.transition_uri, fade in/out cuepoints, durations, curve arrays, beat hashes...).
//
// Which of the plan's JSON fields carry which number is only partly proven: the names the core reads
// are in the spec, the shape of Transition is Apple's. Every lookup below searches the plan
// recursively for a key, so a field nested one level deeper than expected still lands, and anything
// not found is simply left out of the key set.
#import "SGAutoMixWriter.h"
#import "SGAutoMixCrossfade.h"
#import "SGAutoMixRemoteConfig.h"
#import "Core/SGCore.h"
#import <os/lock.h>

static SGAutoMixContextWriter sgContextWriter;
static os_unfair_lock sgContextWriterLock = OS_UNFAIR_LOCK_INIT;

void SGAutoMixSetContextWriter(SGAutoMixContextWriter writer) {
    SGAutoMixContextWriter copy = [writer copy];
    os_unfair_lock_lock(&sgContextWriterLock);
    sgContextWriter = copy;
    os_unfair_lock_unlock(&sgContextWriterLock);
}

// MARK: - Reading the plan

static NSNumber *SGAMXNumber(id value) {
    if ([value isKindOfClass:NSNumber.class]) return value;
    if ([value isKindOfClass:NSString.class]) {
        NSScanner *scanner = [NSScanner scannerWithString:value];
        double number = 0;
        if ([scanner scanDouble:&number]) return @(number);
    }
    return nil;
}

// The first value under `key` anywhere in the plan, depth first.
static id SGAMXFind(id node, NSString *key) {
    if ([node isKindOfClass:NSDictionary.class]) {
        id value = node[key];
        if (value) return value;
        for (id child in [node allValues]) {
            id found = SGAMXFind(child, key);
            if (found) return found;
        }
    } else if ([node isKindOfClass:NSArray.class]) {
        for (id child in node) {
            id found = SGAMXFind(child, key);
            if (found) return found;
        }
    }
    return nil;
}

static NSNumber *SGAMXFirstNumber(NSDictionary *plan, NSArray<NSString *> *keys) {
    for (NSString *key in keys) {
        NSNumber *number = SGAMXNumber(SGAMXFind(plan, key));
        if (number) return number;
    }
    return nil;
}

// A time range is {start, end} in the names the core reads, or a lower/upper pair.
static NSNumber *SGAMXRangeStart(NSDictionary *plan, NSString *range) {
    id node = SGAMXFind(plan, range);
    if ([node isKindOfClass:NSDictionary.class]) {
        for (NSString *key in @[@"start", @"lowerBound", @"from"]) {
            NSNumber *number = SGAMXNumber(node[key]);
            if (number) return number;
        }
    }
    if ([node isKindOfClass:NSArray.class] && [node count] >= 2) return SGAMXNumber(node[0]);
    return nil;
}

static NSNumber *SGAMXRangeEnd(NSDictionary *plan, NSString *range) {
    id node = SGAMXFind(plan, range);
    if ([node isKindOfClass:NSDictionary.class]) {
        for (NSString *key in @[@"end", @"upperBound", @"to"]) {
            NSNumber *number = SGAMXNumber(node[key]);
            if (number) return number;
        }
    }
    if ([node isKindOfClass:NSArray.class] && [node count] >= 2) return SGAMXNumber(node[1]);
    return nil;
}

// MARK: - Automations

// The plan's automation parameter names are Apple's; the matching is by substring, and the table is
// only the set of Spotify curve keys the spec lists.
static NSString *SGAMXCurveKey(NSString *parameter) {
    NSString *name = parameter.lowercaseString;
    if ([name containsString:@"fade"] && [name containsString:@"in"]) return @"audio.fade_in_curves";
    if ([name containsString:@"fade"] && [name containsString:@"out"]) return @"audio.fade_out_curves";
    if ([name containsString:@"eq"] && [name containsString:@"low"]) return @"eq_low_gain_curves";
    if ([name containsString:@"eq"] && [name containsString:@"mid"]) return @"eq_mid_gain_curves";
    if ([name containsString:@"eq"] && [name containsString:@"high"]) return @"eq_high_gain_curves";
    if ([name containsString:@"filter"] && [name containsString:@"cutoff"]) return @"filter_cutoff_curves";
    if ([name containsString:@"filter"] && [name containsString:@"resonance"]) return @"filter_resonance_curves";
    if ([name containsString:@"echo"] && [name containsString:@"send"]) return @"echo_send_level_curves";
    if ([name containsString:@"echo"] && [name containsString:@"feedback"]) return @"echo_feedback_curves";
    if ([name containsString:@"reverb"] && [name containsString:@"send"]) return @"reverb_send_level_curves";
    if ([name containsString:@"reverb"] && [name containsString:@"room"]) return @"reverb_room_size_curves";
    if ([name containsString:@"reverb"] && [name containsString:@"decay"]) return @"reverb_decay_time_curves";
    if ([name containsString:@"delay"] && [name containsString:@"time"]) return @"delay_delay_time_curves";
    if ([name containsString:@"delay"]) return @"delay_dry_wet_curves";
    return nil;
}

// A curve as Spotify takes it: an array of {x, y}, from the plan's points (time, value).
static NSArray *SGAMXCurve(id automation) {
    NSArray *points = [automation isKindOfClass:NSDictionary.class] ? automation[@"points"] : nil;
    if (![points isKindOfClass:NSArray.class]) return nil;
    NSMutableArray *curve = [NSMutableArray array];
    for (id point in points) {
        if (![point isKindOfClass:NSDictionary.class]) continue;
        NSNumber *x = SGAMXNumber(point[@"time"] ?: point[@"x"]);
        NSNumber *y = SGAMXNumber(point[@"value"] ?: point[@"y"]);
        if (x && y) [curve addObject:@{@"x": x, @"y": y}];
    }
    return curve.count ? curve : nil;
}

// MARK: - The key set

NSDictionary<NSString *, id> *SGAutoMixKeysForPlan(NSDictionary *plan, SGAMXTrack *from, SGAMXTrack *to) {
    NSMutableDictionary *keys = [NSMutableDictionary dictionary];
    void (^put)(NSString *, id) = ^(NSString *key, id value) {
        if (value) keys[key] = value;
    };

    put(@"audio.automix", @YES);
    put(@"automix.backend_auto_transition", @YES);
    put(@"automix.mode_on_tracks", @(SGInt(SGKeyAutoMixMode, 1)));
    put(@"audio.automix_mode", @(SGInt(SGKeyAutoMixMode, 1)));
    put(@"automix.playable_uri", to.playableURI);
    put(@"automix.beats_hash", to.beatsHash);
    put(@"audio.beats_hash", to.beatsHash);
    put(@"beatsHash", to.beatsHash);
    put(@"fromBPM", from.bpm > 0 ? @(from.bpm) : nil);
    put(@"toBPM", to.bpm > 0 ? @(to.bpm) : nil);
    if (from.playableURI.length && to.playableURI.length) {
        put(@"automix.transition_uri", [NSString stringWithFormat:@"spotify:transition:%@:%@", from.playableURI, to.playableURI]);
    }

    NSNumber *outStart = SGAMXRangeStart(plan, @"outgoingSongTimeRange");
    NSNumber *outEnd = SGAMXRangeEnd(plan, @"outgoingSongTimeRange");
    NSNumber *inStart = SGAMXRangeStart(plan, @"incomingSongTimeRange");
    NSNumber *inEnd = SGAMXRangeEnd(plan, @"incomingSongTimeRange");
    NSNumber *playAt = SGAMXFirstNumber(plan, @[@"startPlaybackSongTime", @"songTime"]);

    put(@"automix.fade_out_cuepoint.position", outStart);
    put(@"automix.fade_out_cuepoint.origin", outStart ? @"song" : nil);
    put(@"automix.fade_out_cuepoint.tempo", from.bpm > 0 ? @(from.bpm) : nil);
    put(@"automix.fade_in_cuepoint.position", inStart);
    put(@"automix.fade_in_cuepoint.origin", inStart ? @"song" : nil);
    put(@"automix.fade_in_cuepoint.tempo", to.bpm > 0 ? @(to.bpm) : nil);
    put(@"audio.fade_out_start_time", outStart);
    put(@"audio.fade_in_start_time", inStart);
    put(@"audio.fade_out_duration", outStart && outEnd ? @(outEnd.doubleValue - outStart.doubleValue) : nil);
    put(@"audio.fade_in_duration", inStart && inEnd ? @(inEnd.doubleValue - inStart.doubleValue) : nil);
    if (outStart && outEnd && inStart && inEnd) {
        double overlap = MIN(outEnd.doubleValue, inEnd.doubleValue) - MAX(outStart.doubleValue, inStart.doubleValue);
        put(@"audio.fade_overlap", @(MAX(0, overlap)));
    }
    put(@"audio.only_allow_fade_on_advance", @YES);
    put(@"startPlaybackSongTime", playAt);

    NSArray *automations = SGAMXFind(plan, @"automations");
    if ([automations isKindOfClass:NSArray.class]) {
        NSMutableDictionary *curves = [NSMutableDictionary dictionary];
        for (id automation in automations) {
            if (![automation isKindOfClass:NSDictionary.class]) continue;
            NSString *parameter = automation[@"parameter"];
            if (![parameter isKindOfClass:NSString.class]) continue;
            NSString *key = SGAMXCurveKey(parameter);
            NSArray *curve = SGAMXCurve(automation);
            if (key && curve) curves[key] = curve;
        }
        [keys addEntriesFromDictionary:curves];
        NSData *data = [NSJSONSerialization dataWithJSONObject:automations options:0 error:NULL];
        if (data) put(@"audio.speed_automation", [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]);
    }

    // The recipe is the plan itself, which is what "auto" hands Spotify's backend.
    NSData *recipe = [NSJSONSerialization dataWithJSONObject:plan options:0 error:NULL];
    if (recipe) put(@"automix.auto_transition_recipe", [[NSString alloc] initWithData:recipe encoding:NSUTF8StringEncoding]);
    return keys;
}

// MARK: - Writing

void SGAutoMixWritePlan(NSDictionary *plan, SGAMXTrack *from, SGAMXTrack *to) {
    NSDictionary<NSString *, id> *keys = SGAutoMixKeysForPlan(plan, from, to);
    NSData *data = [NSJSONSerialization dataWithJSONObject:keys options:0 error:NULL];
    if (data) {
        [NSUserDefaults.standardUserDefaults setObject:[[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding]
                                               forKey:SGKeyAutoMixLastPlan];
    }

    if (SGFlag(SGKeyAutoMixCrossfadeSetting, NO)) {
        NSInteger milliseconds = SGInt(SGKeyAutoMixLength, 8) * 1000;
        [[SGAutoMixCrossfade shared] want:milliseconds why:to.uri];
        SGAutoMixRemoteConfigApply(YES, milliseconds);
    }

    NSString *transitionURI = keys[@"automix.transition_uri"];
    os_unfair_lock_lock(&sgContextWriterLock);
    SGAutoMixContextWriter writer = sgContextWriter;
    os_unfair_lock_unlock(&sgContextWriterLock);
    if (!writer) {
        // The ESP queue/context hooks are Spotify-private and not ported: keep the keys and say so.
        SGLog(@"AutoMix: not written: no context player (%@)", transitionURI ?: @"no transition URI");
        return;
    }
    NSString *error = nil;
    if (writer(keys, transitionURI, &error)) {
        SGLog(@"AutoMix: written: through context replay");
    } else {
        SGSetEnabled(SGKeyAutoMixQueueDropsKeys, YES);
        SGLog(@"AutoMix: context refused: %@", error ?: @"no reason given");
    }
}
