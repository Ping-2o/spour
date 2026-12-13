// Vibrations > Music Haptics: the Taptic Engine playing along with the song, taps on the drums and a
// rumble under the bass, the way Apple Music's Music Haptics feels, worked out live from the sound.
//
// Spotify plays through Core Audio units of its own (AudioUnitDriver2 in the binary: converter, EQ, mixer
// and a RemoteIO output unit, started with AudioOutputUnitStart(_outputUnit)), with no Objective-C
// method between it and the unit. So Spotify's import of AudioOutputUnitStart is rebound
// (Core/SGRebind.h), and every RemoteIO unit it starts gets a render notify: after each render, the
// buffer bound for the speaker is mixed to mono and handed to the analyzer (SGMusicAnalyzer.h) on
// the render thread, which puts what it hears into a ring of events. That buffer is in the unit's output
// format, the hardware's, not the one Spotify hands the unit (in the simulator 48 kHz float with a buffer
// per channel, whatever the client: harness/audio-effects/sim, harness/haptics/sim), so the analyzer runs at
// the hardware's rate, and a listener on the format follows it to a new one. The render timestamp says when
// that buffer reaches the output; AVAudioSession's output latency (large over Bluetooth) is added, so
// a tap lands when its drum is heard. A thread of this file's own takes the events off the ring and
// schedules them with Core Haptics at those times: each hit a transient, the rumble one looping
// continuous event whose intensity follows the level. The strength scales both as they are played, and
// what Music Haptics follows leaves out the snares' taps (Bass) or the rumble (Beat) there too, so a change
// applies to the next event.
//
// The rebinding and the notify are in place under either look, so the switch works at once;
// with the switch off the notify returns straight away. Listening is not held back to the foreground:
// the sound itself is the gate, since Core Haptics keeps playing for an app whose audio session is,
// the way Apple Music's Music Haptics follows its music onto the lock screen. The sound stopping is
// what stops the haptics: the events end, the rumble goes quiet over its wait, the engine over its own.
// Sound that is not Spotify's own output (Connect, AirPlay to another device, video) never passes
// the unit, and plays no haptics. An engine the system will not start while backgrounded (it may only
// be started in the foreground) is retried while the events keep coming, and catches at the unlock.
//
// Threading: the notify runs on the render thread and only touches atomics, the analyzer and the
// ring; the Core Haptics objects belong to the player thread; the switch, its settings and the app's
// state are set on the main thread.
#import <AudioToolbox/AudioToolbox.h>
#import <AVFoundation/AVFoundation.h>
#import <CoreHaptics/CoreHaptics.h>
#import <mach/mach_time.h>
#import <os/lock.h>
#import <pthread.h>
#import <stdatomic.h>
#import "Core/SGCore.h"
#import "Shared/Audio/SGAudioPipeline.h"
#import "Haptics.h"
#import "SGMusicAnalyzer.h"

// Core Haptics takes about this long from a scheduled time to the Taptic Engine's peak.
static const double kHapticLead = 0.012;
// A tap this late is left out rather than played off the beat.
static const double kLatestTap = 0.05;
// Taps are this strong at most, and the rumble this strong at its level's most, at a strength of 100%.
static const float kTapGain = 1, kRumbleGain = 1;
// The rumble starts over this level and stops once it has stayed under the other this long.
static const float kRumbleStart = 0.05f, kRumbleStop = 0.02f;
static const double kRumbleStopAfter = 0.3;
// A level closer than this to the last one sent is skipped, unless it moved by more than kRumbleStep.
static const double kRumbleInterval = 0.025;
static const float kRumbleStep = 0.08f;
static const NSTimeInterval kRumbleLength = 30;
// Without events for this long, or for this many IO buffers if that is longer, the rumble goes quiet (the
// output stopped rendering), and after the longer wait the engine is stopped.
static const double kQuietAfter = 0.1, kQuietAfterBuffers = 2.5, kEngineStopAfter = 5;
// An engine that would not start is not asked again for this long.
static const double kStartRetryAfter = 2;

enum { kRingSize = 1024, kMonoFrames = 4096 };

#pragma mark - shared between the threads

static atomic_bool sg_enabled, sg_listening;
static atomic_uint sg_generation;
static atomic_uint_fast64_t sg_latencyBits;
static atomic_uint sg_lastFrames;
// The format of the buffers the notify gets: the rate, and the layout packed into one word so the render
// thread never reads half of a change (flags in the low 32 bits, then channels, then bytes per sample).
static atomic_uint_fast64_t sg_sampleRateBits, sg_layout;
static atomic_uint_fast64_t sg_skipped;   // renders whose buffers were not laid out as the format says
// The strength's factor and what is followed, set on the main thread, read on the player thread.
static atomic_uint_fast64_t sg_strengthBits;
static atomic_int sg_follows;
static atomic_int sg_latencyOffsetMs;
// Whether Music Haptics may keep playing outside Spotify (the In the background switch), and what
// the Vibrations preview reads: the level last heard, when, and how many hits there have been.
static atomic_bool sg_background;
static atomic_uint_fast32_t sg_previewLevel;
static atomic_uint_fast64_t sg_previewAt;
static atomic_uint sg_previewHits;

static SGMusicEvent sg_ring[kRingSize];
static atomic_uint sg_head, sg_tail;   // head moved by the render thread, tail by the player thread
static dispatch_semaphore_t sg_wake;

static double sg_secondsPerTick;

static void storeDouble(atomic_uint_fast64_t *slot, double value) {
    uint64_t bits;
    memcpy(&bits, &value, sizeof bits);
    atomic_store(slot, bits);
}

static double loadDouble(atomic_uint_fast64_t *slot) {
    uint64_t bits = atomic_load(slot);
    double value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

#pragma mark - the render thread

static SGMusicAnalyzer sg_analyzer;
static float sg_mono[kMonoFrames];

static void pushEvent(const SGMusicEvent *event, void *context) {
    // The Vibrations preview reads this without the ring: the last level and its time, and a count
    // of the hits, so a card can follow the song without taking events from the player thread.
    if (event->kind == SGMusicEventLevel) {
        uint32_t bits;
        float value = event->intensity;
        memcpy(&bits, &value, sizeof bits);
        atomic_store_explicit(&sg_previewLevel, bits, memory_order_relaxed);
        atomic_store_explicit(&sg_previewAt, event->hostTime, memory_order_relaxed);
    } else {
        atomic_fetch_add_explicit(&sg_previewHits, 1, memory_order_relaxed);
    }
    unsigned head = atomic_load_explicit(&sg_head, memory_order_relaxed);
    // Acquire: the consumer's tail store, and with it the slots it has finished reading, are seen
    // before this event is written into one.
    unsigned tail = atomic_load_explicit(&sg_tail, memory_order_acquire);
    if (head - tail >= kRingSize) return;
    sg_ring[head & (kRingSize - 1)] = *event;
    // Release: the event is in the ring before the head that publishes it.
    atomic_store_explicit(&sg_head, head + 1, memory_order_release);
}

// For the Vibrations preview (VibrationsScene.h): the level the analyzer last sent, for a moment
// after it, and the count of hits so far. Safe from any thread.
void SGVibrationsLive(float *level, BOOL *rumble, NSUInteger *hits) {
    float value = 0;
    if (sg_secondsPerTick > 0) {
        uint64_t at = atomic_load_explicit(&sg_previewAt, memory_order_relaxed);
        // Signed: the render timestamp can be a moment ahead of now.
        double age = ((double)mach_absolute_time() - (double)at) * sg_secondsPerTick;
        if (at && age >= 0 && age < 0.15) {
            uint32_t bits = (uint32_t)atomic_load_explicit(&sg_previewLevel, memory_order_relaxed);
            memcpy(&value, &bits, sizeof value);
        }
    }
    if (level) *level = value;
    if (rumble) *rumble = value > 0.05f;
    if (hits) *hits = atomic_load_explicit(&sg_previewHits, memory_order_relaxed);
}

static inline float sampleAt(const void *data, UInt32 index, UInt32 bytes, BOOL isFloat, UInt32 fraction) {    if (bytes == 4) {
        if (isFloat) return ((const float *)data)[index];
        int32_t value = ((const int32_t *)data)[index];
        return fraction ? (float)((double)value / (double)(1u << fraction)) : (float)(value / 2147483648.0);
    }
    return ((const int16_t *)data)[index] / 32768.0f;
}

// The hardware's format is float with a buffer per channel, but it is read rather than assumed (readFormat),
// and buffers not laid out the way it says are left alone rather than read as noise: the format read at the
// start can be a moment old.
static OSStatus rendered(void *refCon, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *timestamp, UInt32 bus,
                         UInt32 frames, AudioBufferList *data) {
    if (!(*flags & kAudioUnitRenderAction_PostRender) || bus != 0 || !data || !data->mNumberBuffers || !frames) return noErr;
    if (!atomic_load_explicit(&sg_listening, memory_order_relaxed)) return noErr;
    if (*flags & kAudioUnitRenderAction_OutputIsSilence) return noErr;

    uint64_t layout = atomic_load_explicit(&sg_layout, memory_order_relaxed);
    UInt32 formatFlags = (UInt32)layout, channels = (UInt32)(layout >> 32) & 0xffff, bytes = (UInt32)(layout >> 48);
    BOOL isFloat = (formatFlags & kAudioFormatFlagIsFloat) != 0;
    BOOL split = (formatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    UInt32 fraction = (formatFlags & kLinearPCMFormatFlagsSampleFractionMask) >> kLinearPCMFormatFlagsSampleFractionShift;
    if ((bytes != 2 && bytes != 4) || channels < 1) return noErr;
    BOOL fits = split ? data->mNumberBuffers == channels : data->mNumberBuffers == 1 && data->mBuffers[0].mNumberChannels == channels;
    for (UInt32 b = 0; fits && b < data->mNumberBuffers; b++) {
        fits = data->mBuffers[b].mData && data->mBuffers[b].mDataByteSize == frames * bytes * (split ? 1 : channels);
    }
    if (!fits) {
        atomic_fetch_add_explicit(&sg_skipped, 1, memory_order_relaxed);
        return noErr;
    }

    double sampleRate = loadDouble(&sg_sampleRateBits);
    static double analyzedRate;
    static unsigned analyzedGeneration;
    unsigned generation = atomic_load_explicit(&sg_generation, memory_order_relaxed);
    if (sampleRate <= 0) return noErr;
    if (sampleRate != analyzedRate || generation != analyzedGeneration) {
        SGMusicAnalyzerReset(&sg_analyzer, sampleRate, 1 / sg_secondsPerTick);
        analyzedRate = sampleRate;
        analyzedGeneration = generation;
    }
    atomic_store_explicit(&sg_lastFrames, frames, memory_order_relaxed);

    // The first two channels; a mono output is both.
    const void *left = data->mBuffers[0].mData, *right = split && channels > 1 ? data->mBuffers[1].mData : left;
    UInt32 stride = split ? 1 : channels, rightOffset = !split && channels > 1 ? 1 : 0;

    uint64_t hostTime = (timestamp->mFlags & kAudioTimeStampHostTimeValid) ? timestamp->mHostTime : mach_absolute_time();
    unsigned headBefore = atomic_load_explicit(&sg_head, memory_order_relaxed);
    for (UInt32 done = 0; done < frames;) {
        UInt32 count = MIN(frames - done, (UInt32)kMonoFrames);
        for (UInt32 i = 0; i < count; i++) {
            UInt32 at = (done + i) * stride;
            sg_mono[i] = 0.5f * (sampleAt(left, at, bytes, isFloat, fraction) + sampleAt(right, at + rightOffset, bytes, isFloat, fraction));
        }
        uint64_t chunkTime = hostTime + (uint64_t)(done / sampleRate / sg_secondsPerTick);
        SGMusicAnalyzerProcess(&sg_analyzer, sg_mono, count, chunkTime, pushEvent, NULL);
        done += count;
    }
    if (atomic_load_explicit(&sg_head, memory_order_relaxed) != headBefore) dispatch_semaphore_signal(sg_wake);
    return noErr;
}

#pragma mark - the output unit


static NSString *fourCC(UInt32 code) {
    char text[5] = {(char)(code >> 24), (char)(code >> 16), (char)(code >> 8), (char)code, 0};
    return @(text);
}

static NSString *formatText(AudioStreamBasicDescription format) {
    if (format.mFormatID != kAudioFormatLinearPCM) return [NSString stringWithFormat:@"'%@'", fourCC(format.mFormatID)];
    return [NSString stringWithFormat:@"%.0f Hz, %u channels, %u-bit %@%@", format.mSampleRate, (unsigned)format.mChannelsPerFrame,
            (unsigned)format.mBitsPerChannel, (format.mFormatFlags & kAudioFormatFlagIsFloat) ? @"float" : @"integer",
            (format.mFormatFlags & kAudioFormatFlagIsNonInterleaved) ? @", a buffer per channel" : @", interleaved"];
}

// The format the notify's buffers are in: the RemoteIO unit's output side (element 0, output scope), the
// hardware's, not the one Spotify hands the unit (the input scope). A format the analyzer cannot read
// leaves the buffers alone.
static void readFormat(AudioUnit unit) {
    AudioStreamBasicDescription format = {0}, client = {0};
    UInt32 size = sizeof format;
    OSStatus status = AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &format, &size);
    size = sizeof client;
    AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &client, &size);
    UInt32 bytes = format.mBitsPerChannel / 8;
    BOOL takes = status == noErr && format.mFormatID == kAudioFormatLinearPCM && format.mSampleRate > 0 && format.mChannelsPerFrame >= 1
                 && (bytes == 2 || bytes == 4) && ((format.mFormatFlags & kAudioFormatFlagIsFloat) || (format.mFormatFlags & kAudioFormatFlagIsSignedInteger));
    // Spotify starts its output again after every pause; the format is logged when it is not the last one.
    // Spotify's thread and a format change's may both be here.
    static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
    static NSString *logged;
    NSString *text = [NSString stringWithFormat:@"music haptics: listening to Spotify's output at %@, from %@ Spotify hands it%@", formatText(format),
                      formatText(client), takes ? @"" : [NSString stringWithFormat:@"; not a format the analyzer reads (status %d), nothing plays", (int)status]];
    os_unfair_lock_lock(&lock);
    BOOL changed = ![text isEqualToString:logged];
    logged = text;
    os_unfair_lock_unlock(&lock);
    if (changed) SGLog(@"%@", text);
    if (!takes) {
        atomic_store(&sg_layout, 0);
        return;
    }
    storeDouble(&sg_sampleRateBits, format.mSampleRate);
    atomic_store(&sg_layout, (uint64_t)format.mFormatFlags | (uint64_t)(format.mChannelsPerFrame & 0xffff) << 32 | (uint64_t)bytes << 48);
}

#pragma mark - the player thread

static CHHapticEngine *sg_engine;
static BOOL sg_engineRunning;
static atomic_bool sg_engineStopped;
static id<CHHapticAdvancedPatternPlayer> sg_rumble;
static BOOL sg_rumbling;
static double sg_rumbleSentAt, sg_quietSince;
static float sg_rumbleSent;

typedef struct {
    NSUInteger taps, late, levels;
    double leadSum, leadMin;
} Stats;
static Stats sg_stats;

static double hostSeconds(uint64_t ticks) {
    return ticks * sg_secondsPerTick;
}

static float strength(void) {
    return (float)loadDouble(&sg_strengthBits);
}

static BOOL startEngine(void) {
    static double retryAt;
    // The capability is asked again rather than cached: a container can answer no at launch and yes
    // once its guest app is on screen, and a no remembered forever would keep Music Haptics dead.
    static BOOL complained;
    if (!CHHapticEngine.capabilitiesForHardware.supportsHaptics) {
        if (!complained) {
            complained = YES;
            SGLog(@"music haptics: this device has no Taptic Engine for Core Haptics");
        }
        return NO;
    }
    NSError *error = nil;
    if (!sg_engine) {
        // Spotify's own session rather than a new one, and haptics only, so nothing touches its audio.
        // Inside a container (LiveContainer and the like) the guest app does not own the audio session,
        // so that initialiser can hand back nil; the engine is then built without one, which is all
        // haptics-only playback needs, rather than giving the feature up.
        sg_engine = [[CHHapticEngine alloc] initWithAudioSession:AVAudioSession.sharedInstance error:&error];
        if (!sg_engine) {
            SGLog(@"music haptics: no engine on Spotify's audio session (%@), trying one without", error);
            error = nil;
            sg_engine = [[CHHapticEngine alloc] initAndReturnError:&error];
        }
        if (!sg_engine) {
            // Discarded rather than kept, so the next event tries to build one again instead of this
            // nil being the last word for the rest of the launch.
            SGLog(@"music haptics: no haptic engine: %@", error);
            retryAt = hostSeconds(mach_absolute_time()) + kStartRetryAfter;
            return NO;
        }
        sg_engine.playsHapticsOnly = YES;
        sg_engine.autoShutdownEnabled = NO;
        sg_engine.stoppedHandler = ^(CHHapticEngineStoppedReason reason) {
            atomic_store(&sg_engineStopped, true);
            SGLog(@"music haptics: the engine stopped (reason %ld)", (long)reason);
        };
        sg_engine.resetHandler = ^{
            atomic_store(&sg_engineStopped, true);
            SGLog(@"music haptics: the engine was reset");
        };
    }
    if (atomic_exchange(&sg_engineStopped, false)) {
        sg_engineRunning = NO;
        sg_rumble = nil;
        sg_rumbling = NO;
    }
    if (sg_engineRunning) return YES;
    double now = hostSeconds(mach_absolute_time());
    if (now < retryAt) return NO;
    if (![sg_engine startAndReturnError:&error]) {
        retryAt = now + kStartRetryAfter;
        static int logged;
        if (logged++ < 3) SGLog(@"music haptics: the engine did not start: %@", error);
        // An engine that would not start is thrown away, so the next try builds a fresh one: a container
        // can refuse the first engine and allow the next, and keeping the dead one would never retry it.
        if (!sg_engineRunning) {
            sg_engine = nil;
            atomic_store(&sg_engineStopped, false);
        }
        return NO;
    }
    sg_engineRunning = YES;
    return YES;
}

static BOOL engineLost(NSError *error) {
    return error && (error.code == CHHapticErrorCodeEngineNotRunning || error.code == CHHapticErrorCodeServerInterrupted);
}

static void stopEngine(void) {
    if (atomic_exchange(&sg_engineStopped, false)) {
        sg_engineRunning = NO;
        sg_rumble = nil;
        sg_rumbling = NO;
    }
    if (sg_rumble && sg_rumbling && sg_engineRunning) {
        // Core Haptics raises an ObjC exception when an error-returning call fails with error:nil.
        NSError *error = nil;
        [sg_rumble stopAtTime:CHHapticTimeImmediate error:&error];
    }
    sg_rumble = nil;
    sg_rumbling = NO;
    if (sg_engineRunning) [sg_engine stopWithCompletionHandler:nil];
    sg_engineRunning = NO;
}

// When `hostTime`'s sound is heard, in the engine's clock; `lead` is how far ahead of now that is.
static NSTimeInterval engineTime(uint64_t hostTime, double *lead) {
    double now = hostSeconds(mach_absolute_time());
    double heard = hostSeconds(hostTime) + loadDouble(&sg_latencyBits) + atomic_load(&sg_latencyOffsetMs) / 1000.0 - kHapticLead;
    *lead = heard - now;
    return sg_engine.currentTime + MAX(0, *lead);
}

static CHHapticEventParameter *parameter(CHHapticEventParameterID identifier, float value) {
    return [[CHHapticEventParameter alloc] initWithParameterID:identifier value:value];
}

static void playTap(const SGMusicEvent *event) {
    double lead;
    NSTimeInterval at = engineTime(event->hostTime, &lead);
    if (lead < -kLatestTap) {
        sg_stats.late++;
        return;
    }
    CHHapticEvent *hit = [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticTransient parameters:@[
        parameter(CHHapticEventParameterIDHapticIntensity, MIN(1, event->intensity * kTapGain * strength())),
        parameter(CHHapticEventParameterIDHapticSharpness, event->sharpness),
    ] relativeTime:0];
    NSError *error = nil;
    CHHapticPattern *pattern = [[CHHapticPattern alloc] initWithEvents:@[hit] parameters:@[] error:&error];
    id<CHHapticPatternPlayer> player = pattern ? [sg_engine createPlayerWithPattern:pattern error:&error] : nil;
    if (!player || ![player startAtTime:at error:&error]) {
        static int logged;
        if (logged++ < 3) SGLog(@"music haptics: a tap did not play: %@", error);
        if (engineLost(error)) atomic_store(&sg_engineStopped, true);
        return;
    }
    sg_stats.taps++;
    sg_stats.leadSum += lead;
    sg_stats.leadMin = sg_stats.taps == 1 ? lead : MIN(sg_stats.leadMin, lead);
}

static void stopRumble(NSTimeInterval at) {
    if (!sg_rumbling) return;
    if (sg_rumble && sg_engineRunning && !atomic_load(&sg_engineStopped)) {
        NSError *error = nil;
        if (![sg_rumble stopAtTime:at error:&error]) {
            if (engineLost(error)) atomic_store(&sg_engineStopped, true);
            else if (error.code == CHHapticErrorCodeInvalidPatternPlayer) sg_rumble = nil;
        }
    }
    sg_rumbling = NO;
}

static void playLevel(const SGMusicEvent *event) {
    sg_stats.levels++;
    double lead;
    NSTimeInterval at = engineTime(event->hostTime, &lead);
    double heard = hostSeconds(event->hostTime);
    // Whether it rumbles is decided at 100%, so the strength changes how hard, not how often.
    float level = MIN(1, event->intensity * kRumbleGain);
    float played = MIN(1, level * strength());

    if (level < kRumbleStop) {
        if (!sg_quietSince) sg_quietSince = heard;
        if (heard - sg_quietSince >= kRumbleStopAfter) stopRumble(at);
    } else {
        sg_quietSince = 0;
    }
    if (!sg_rumbling && level < kRumbleStart) return;
    if (sg_rumbling && heard - sg_rumbleSentAt < kRumbleInterval && fabsf(level - sg_rumbleSent) < kRumbleStep) return;

    NSError *error = nil;
    if (!sg_rumble) {
        // Sharpness 0 under a control that adds the level's own.
        CHHapticEvent *hum = [[CHHapticEvent alloc] initWithEventType:CHHapticEventTypeHapticContinuous parameters:@[
            parameter(CHHapticEventParameterIDHapticIntensity, 1),
            parameter(CHHapticEventParameterIDHapticSharpness, 0),
        ] relativeTime:0 duration:kRumbleLength];
        CHHapticPattern *pattern = [[CHHapticPattern alloc] initWithEvents:@[hum] parameters:@[] error:&error];
        sg_rumble = pattern ? [sg_engine createAdvancedPlayerWithPattern:pattern error:&error] : nil;
        sg_rumble.loopEnabled = YES;
        if (!sg_rumble) {
            static int logged;
            if (logged++ < 3) SGLog(@"music haptics: no rumble: %@", error);
            if (engineLost(error)) atomic_store(&sg_engineStopped, true);
            return;
        }
    }
    NSArray<CHHapticDynamicParameter *> *controls = @[
        [[CHHapticDynamicParameter alloc] initWithParameterID:CHHapticDynamicParameterIDHapticIntensityControl value:played relativeTime:0],
        [[CHHapticDynamicParameter alloc] initWithParameterID:CHHapticDynamicParameterIDHapticSharpnessControl value:event->sharpness relativeTime:0],
    ];
    if (!sg_rumbling) {
        if (![sg_rumble sendParameters:controls atTime:CHHapticTimeImmediate error:&error]
            || ![sg_rumble startAtTime:at error:&error]) {
            static int logged;
            if (logged++ < 3) SGLog(@"music haptics: the rumble did not start: %@", error);
            if (engineLost(error)) atomic_store(&sg_engineStopped, true);
            sg_rumble = nil;
            return;
        }
        sg_rumbling = YES;
    } else {
        if (![sg_rumble sendParameters:controls atTime:at error:&error]) {
            if (engineLost(error)) atomic_store(&sg_engineStopped, true);
            else if (error.code == CHHapticErrorCodeInvalidPatternPlayer) {
                sg_rumble = nil;
                sg_rumbling = NO;
            }
            return;
        }
    }
    sg_rumbleSentAt = heard;
    sg_rumbleSent = level;
}

static void report(void) {
    static double lastReport;
    static int reports;
    double now = hostSeconds(mach_absolute_time());
    if (!lastReport) lastReport = now;
    if (now - lastReport < 30 || reports >= 4 || !sg_stats.levels) return;
    lastReport = now;
    reports++;
    SGLog(@"music haptics: %lu taps (%lu too late), lead %.0f ms on average and %.0f ms at the least, %lu levels, rumble %@, buffers of %u frames at %.0f Hz (%llu skipped), output latency %.0f ms, strength %.0f%%, follows %d",
          (unsigned long)sg_stats.taps, (unsigned long)sg_stats.late, sg_stats.taps ? sg_stats.leadSum / sg_stats.taps * 1000 : 0, sg_stats.leadMin * 1000,
          (unsigned long)sg_stats.levels, sg_rumbling ? @"on" : @"off", atomic_load(&sg_lastFrames), loadDouble(&sg_sampleRateBits),
          (unsigned long long)atomic_load(&sg_skipped), loadDouble(&sg_latencyBits) * 1000, strength() * 100, atomic_load(&sg_follows));
    sg_stats = (Stats){0};
}

static double quietAfter(void) {
    double rate = loadDouble(&sg_sampleRateBits);
    double buffer = rate > 0 ? atomic_load(&sg_lastFrames) / rate : 0;
    return MAX(kQuietAfter, kQuietAfterBuffers * buffer);
}

static void *playerLoop(void *unused) {
    pthread_setname_np("spotifyglass.music-haptics");
    double lastEvent = 0;
    BOOL idle = YES;
    for (;;) {
        dispatch_time_t wait = idle ? DISPATCH_TIME_FOREVER : dispatch_time(DISPATCH_TIME_NOW, (int64_t)(quietAfter() * NSEC_PER_SEC));
        dispatch_semaphore_wait(sg_wake, wait);
        @autoreleasepool {
            double now = hostSeconds(mach_absolute_time());
            if (!atomic_load(&sg_listening)) {
                // Dropping everything: take the head with acquire, give the tail back with release.
                atomic_store_explicit(&sg_tail, atomic_load_explicit(&sg_head, memory_order_acquire), memory_order_release);
                stopEngine();
                idle = YES;
                continue;
            }
            SGMusicFollows follows = (SGMusicFollows)atomic_load(&sg_follows);
            BOOL rumbles = follows != SGMusicFollowsBeat, snares = follows != SGMusicFollowsBass;
            if (!rumbles) stopRumble(CHHapticTimeImmediate);
            BOOL any = NO;
            // Acquire: an event is in the ring before the head that published it.
            unsigned head = atomic_load_explicit(&sg_head, memory_order_acquire), tail = atomic_load_explicit(&sg_tail, memory_order_relaxed);
            if (tail != head && startEngine()) {
                for (; tail != head; tail++) {
                    SGMusicEvent event = sg_ring[tail & (kRingSize - 1)];
                    if (event.kind == SGMusicEventLevel) {
                        if (rumbles) playLevel(&event);
                    } else if (event.kind == SGMusicEventKick || snares) {
                        playTap(&event);
                    }
                    if (atomic_load(&sg_engineStopped)) break;
                }
                any = YES;
            }
            // Release: every slot read is finished before the producer is given them back.
            atomic_store_explicit(&sg_tail, head, memory_order_release);
            if (any) {
                lastEvent = now;
                idle = NO;
                report();
                continue;
            }
            if (now - lastEvent >= quietAfter()) stopRumble(CHHapticTimeImmediate);
            if (now - lastEvent >= kEngineStopAfter) {
                stopEngine();
                idle = YES;
            }
        }
    }
    return NULL;
}

#pragma mark - the switch and the app

static void readLatency(void) {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    storeDouble(&sg_latencyBits, session.outputLatency);
    static int logged;
    if (logged++ < 6) SGLog(@"music haptics: output latency %.0f ms, IO buffer %.0f ms, route %@", session.outputLatency * 1000, session.IOBufferDuration * 1000, session.currentRoute.outputs.firstObject.portType);
}

static void updateListening(void) {
    // The switch is the only gate in the foreground. In the background, the In the background
    // switch is a second one: with it off, the taps and the rumble stop when Spotify leaves the
    // screen and come back with it. Core Haptics keeps playing while the app's audio session is
    // active, so nothing else has to stop them.
    BOOL backgrounded = UIApplication.sharedApplication.applicationState == UIApplicationStateBackground;
    BOOL listening = atomic_load(&sg_enabled) && (!backgrounded || atomic_load(&sg_background));
    if (atomic_exchange(&sg_listening, listening) == listening) return;
    if (listening) {
        atomic_fetch_add(&sg_generation, 1);
        readLatency();
        static dispatch_once_t once;
        dispatch_once(&once, ^{
            pthread_attr_t attributes;
            pthread_attr_init(&attributes);
            pthread_attr_set_qos_class_np(&attributes, QOS_CLASS_USER_INTERACTIVE, 0);
            pthread_t thread;
            pthread_create(&thread, &attributes, playerLoop, NULL);
            pthread_attr_destroy(&attributes);
        });
    }
    dispatch_semaphore_signal(sg_wake);
}

void SGSetMusicHapticsEnabled(BOOL on) {
    if (!sg_wake) return;
    atomic_store(&sg_enabled, on);
    updateListening();
}

static void readSettings(void) {
    storeDouble(&sg_strengthBits, SGHapticsStrength(SGKeyMusicStrength));
    atomic_store(&sg_follows, (int)SGMusicHapticsFollows());
    atomic_store(&sg_latencyOffsetMs, (int)MAX(-200, MIN(200, SGInt(SGKeyMusicLatency, 0))));
    atomic_store(&sg_background, SGEnabled(SGKeyMusicBackground));
}

void SGMusicHapticsSettingsChanged(void) {
    if (!sg_wake) return;
    readSettings();
    updateListening();
    // A rumble that is not to play any more stops now rather than with the next event.
    dispatch_semaphore_signal(sg_wake);
}

%ctor {
    SGMigrateKey(SGKeyMusicHapticsWas, SGKeyMusicHaptics);
    SGMigrateKey(SGKeyMusicStrengthWas, SGKeyMusicStrength);
    SGMigrateKey(SGKeyMusicFollowsWas, SGKeyMusicFollows);
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    sg_secondsPerTick = (double)timebase.numer / timebase.denom / 1e9;
    // The state the switch and the player thread need comes first, so a registration that fails below
    // leaves the switch working (it just has no audio to follow) instead of the whole feature dead and
    // silent: everything downstream is gated on sg_wake.
    sg_wake = dispatch_semaphore_create(0);
    readSettings();
    atomic_store(&sg_enabled, SGFlag(SGKeyMusicHaptics, NO));
    static const SGAudioProcessor processor = {readFormat, rendered};
    if (!SGAudioPipelineRegister(SGAudioStageHaptics, &processor)) {
        // Spotify's AudioOutputUnitStart could not be rebound (a container whose process layout differs,
        // for one), so nothing will reach the analyzer and no haptics can play. Say so rather than
        // returning quietly, which used to leave the switch doing nothing with no clue why.
        SGLog(@"music haptics: Spotify's output could not be tapped (rebind failed); Music Haptics will not play");
    }
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        // By the first foreground the whole app is loaded, so a rebind that could not find Spotify's
        // output at launch (a container that loads it late) gets another try here; this is also what
        // first turns listening on for a switch already stored on, since the constructor only stores it.
        static const SGAudioProcessor retryProcessor = {readFormat, rendered};
        if (!SGAudioPipelineAvailable()) SGAudioPipelineRegister(SGAudioStageHaptics, &retryProcessor);
        // An engine the system refused to start while backgrounded catches here, when it may again.
        updateListening();
    }];
    [center addObserverForName:AVAudioSessionRouteChangeNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        if (atomic_load(&sg_listening)) readLatency();
    }];
    // In the background the In the background switch decides whether the haptics go on; coming
    // back, they do.
    for (NSString *name in @[UIApplicationDidEnterBackgroundNotification, UIApplicationWillEnterForegroundNotification]) {
        [center addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            updateListening();
        }];
    }
}
