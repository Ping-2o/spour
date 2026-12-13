#import <Accelerate/Accelerate.h>
#import <ShazamKit/ShazamKit.h>
#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"
#import "SGSongChunk.h"
#import "SGSongFind.h"
#import "SGSongListener.h"
#import "SGSongMatch.h"
#import "SGSongRecorder.h"
#import "SGShazam.h"
#import "SGWaveSync.h"

static const NSUInteger kFFTLog = 10;          // 1024 points
static const NSUInteger kFFT = 1 << kFFTLog;
enum { kBands = 6 };
static const double kAskEvery = 5;             // seconds between Shazam asks
static const double kAskAfter = 3;             // enough audio before the first
static const double kChunkKeep = 30;           // seconds of chunks kept for signatures

// The tap's buffer is reused as soon as its block returns, and chunks outlive it (signatures are
// built from them later), so every buffer is copied once.
static AVAudioPCMBuffer *SGCopyOfBuffer(AVAudioPCMBuffer *buffer) {
    AVAudioPCMBuffer *copy = [[AVAudioPCMBuffer alloc] initWithPCMFormat:buffer.format frameCapacity:buffer.frameLength];
    if (!copy) return nil;
    copy.frameLength = buffer.frameLength;
    AVAudioChannelCount channels = buffer.format.channelCount;
    if (buffer.floatChannelData && copy.floatChannelData) {
        for (AVAudioChannelCount c = 0; c < channels; c++)
            memcpy(copy.floatChannelData[c], buffer.floatChannelData[c], buffer.frameLength * sizeof(float));
    } else if (buffer.int16ChannelData && copy.int16ChannelData) {
        for (AVAudioChannelCount c = 0; c < channels; c++)
            memcpy(copy.int16ChannelData[c], buffer.int16ChannelData[c], buffer.frameLength * sizeof(int16_t));
    }
    return copy;
}

@implementation SGSongListener {
    dispatch_queue_t _queue;
    AVAudioEngine *_engine;
    AVAudioConverter *_converter;
    AVAudioFormat *_format;
    NSMutableArray<SGSongChunk *> *_chunks;
    double _began;
    BOOL _asking;
    BOOL _running;
    BOOL _matched;
    BOOL _ownsSession;
    BOOL _paused;
    BOOL _pausedSpotify;
    double _heardAt;
    double _restartedAt;
    double _lastAsk;
    NSTimer *_clock;
    FFTSetup _fft;
    float *_window;
    float _bandPeaks[kBands];
    float _low;
    float _lowPeak;
    float _rise;
    NSInteger _sinceBeat;
    NSString *_savedCategory;
    NSString *_savedMode;
    AVAudioSessionCategoryOptions _savedOptions;
    BOOL _keepsListening;
    SGWaveSync *_waveSync;
    SGSongRecorder *_recorder;
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _queue = dispatch_queue_create("spotifyglass.song-listener", DISPATCH_QUEUE_SERIAL);
    _chunks = [NSMutableArray array];
    _fft = vDSP_create_fftsetup((vDSP_Length)kFFTLog, kFFTRadix2);
    _window = calloc(kFFT, sizeof(float));
    vDSP_hann_window(_window, kFFT, vDSP_HANN_NORM);
    _waveSync = [SGWaveSync new];
    return self;
}

- (void)dealloc {
    [_clock invalidate];
    if (_fft) vDSP_destroy_fftsetup(_fft);
    free(_window);
}

- (double)elapsed {
    return _began > 0 ? CACurrentMediaTime() - _began : 0;
}

- (SGWaveSync *)waveSync { return _waveSync; }
- (SGSongRecorder *)recorder { return _recorder; }
- (void)setRecorder:(SGSongRecorder *)recorder { _recorder = recorder; }
- (BOOL)pausedSpotify { return _pausedSpotify; }
- (BOOL)keepsListening { return _keepsListening; }
- (void)setKeepsListening:(BOOL)keepsListening { _keepsListening = keepsListening; }

#pragma mark - starting

- (void)start {
    if (_running) return;
    AVAudioSession *session = AVAudioSession.sharedInstance;
    if (session.recordPermission == AVAudioSessionRecordPermissionDenied) {
        [self reportProblem:@"No access to the microphone"
                        note:@"Allow Spotify to use the microphone in Settings to recognize songs."];
        return;
    }
    if (session.recordPermission == AVAudioSessionRecordPermissionUndetermined) {
        __weak typeof(self) weakSelf = self;
        [session requestRecordPermission:^(BOOL granted) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (granted) [weakSelf start];
                else [weakSelf reportProblem:@"No access to the microphone"
                                         note:@"Allow Spotify to use the microphone in Settings to recognize songs."];
            });
        }];
        return;
    }
    [self startMicrophone];
}

- (void)reportProblem:(NSString *)title note:(NSString *)note {
    SGLog(@"song listener: %@ (%@)", title, note);
    if (self.onEnd) self.onEnd(SGSongListenerEndProblem, [NSString stringWithFormat:@"%@\n%@", title, note]);
}

- (void)pauseSpotify {
    if (_pausedSpotify) return;
    id<SPTPlayer> player = SGPlayer();
    if (!player) return;
    [player pause:nil];
    _pausedSpotify = YES;
}

- (void)startMicrophone {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    _savedCategory = session.category;
    _savedMode = session.mode;
    _savedOptions = session.categoryOptions;
    NSError *error = nil;
    if (![session setCategory:AVAudioSessionCategoryRecord mode:AVAudioSessionModeMeasurement options:0 error:&error]) {
        [self reportProblem:@"Couldn't start listening" note:error.localizedDescription ?: @"The microphone could not be opened."];
        return;
    }
    if (![session setActive:YES error:&error]) {
        [self reportProblem:@"Couldn't start listening" note:error.localizedDescription ?: @"Another app may be using the microphone."];
        return;
    }
    _ownsSession = YES;
    [self pauseSpotify];

    _engine = [AVAudioEngine new];
    AVAudioInputNode *input = _engine.inputNode;
    AVAudioFormat *format = [input outputFormatForBus:0];
    if (!format || format.channelCount == 0) {
        [self giveSessionBack];
        [self reportProblem:@"Couldn't start listening" note:@"Another app may be using the microphone."];
        return;
    }
    _format = format;
    __weak typeof(self) weakSelf = self;
    [input installTapOnBus:0 bufferSize:4096 format:format block:^(AVAudioPCMBuffer *buffer, AVAudioTime *when) {
        typeof(self) self = weakSelf;
        if (!self) return;
        [self take:buffer at:CACurrentMediaTime() - self->_began];
    }];
    if (![_engine startAndReturnError:&error]) {
        [input removeTapOnBus:0];
        [self giveSessionBack];
        [self reportProblem:@"Couldn't start listening" note:error.localizedDescription ?: @"Another app may be using the microphone."];
        return;
    }
    _began = CACurrentMediaTime();
    _restartedAt = _began;
    _running = YES;
    _paused = NO;
    _matched = NO;
    _lastAsk = 0;
    if (self.onAsking) self.onAsking(NO);
    [self beginClock];
}

- (void)beginClock {
    [_clock invalidate];
    _clock = [NSTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}

- (void)giveSessionBack {
    if (!_ownsSession) return;
    _ownsSession = NO;
    AVAudioSession *session = AVAudioSession.sharedInstance;
    [session setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
    if (_savedCategory) [session setCategory:_savedCategory mode:_savedMode options:_savedOptions error:nil];
}

- (void)pause {
    if (!_running || _paused) return;
    _paused = YES;
    [_engine pause];
    [_clock invalidate];
    _clock = nil;
}

- (BOOL)resume {
    if (!_running || !_paused) return NO;
    NSError *error = nil;
    if (![_engine startAndReturnError:&error]) {
        [self reportProblem:@"Couldn't start listening" note:error.localizedDescription ?: @"Another app may be using the microphone."];
        return NO;
    }
    _paused = NO;
    [self beginClock];
    return YES;
}

- (void)stop {
    if (!_running) return;
    _running = NO;
    [_clock invalidate];
    _clock = nil;
    [_engine.inputNode removeTapOnBus:0];
    [_engine stop];
    _engine = nil;
    [self giveSessionBack];
    if (_pausedSpotify) {
        _pausedSpotify = NO;
        [SGPlayer() resume:nil];
    }
    [_recorder cancel];
}

- (void)finish:(SGSongListenerEnd)end {
    [self stop];
    if (self.onEnd) self.onEnd(end, nil);
}

#pragma mark - heard audio

- (void)take:(AVAudioPCMBuffer *)buffer at:(double)time {
    if (!buffer || buffer.frameLength == 0) return;
    AVAudioPCMBuffer *copy = SGCopyOfBuffer(buffer);
    if (!copy) return;
    SGSongChunk *chunk = [SGSongChunk new];
    chunk.buffer = copy;
    chunk.time = MAX(0, time);
    [_recorder append:copy];
    [_waveSync addSamples:copy.floatChannelData[0] count:copy.frameLength rate:copy.format.sampleRate at:chunk.time];
    @synchronized (_chunks) {
        [_chunks addObject:chunk];
        while (_chunks.count && _chunks.firstObject.time + kChunkKeep < time) [_chunks removeObjectAtIndex:0];
    }

    float level = 0, beat = 0;
    float bands[kBands] = {0};
    [self measure:copy level:&level bands:bands beat:&beat];
    _heardAt = time;
    if (self.onLevel) {
        NSMutableArray<NSNumber *> *list = [NSMutableArray array];
        for (NSUInteger i = 0; i < kBands; i++) [list addObject:@(bands[i])];
        dispatch_async(dispatch_get_main_queue(), ^{ if (self.onLevel) self.onLevel(level, list, beat); });
    }
}

// Level is RMS, the bands are six log-spaced sums of the magnitude spectrum, and a beat is the low
// band rising over its own decaying peak. All of it is display only; the matching is Shazam's.
- (void)measure:(AVAudioPCMBuffer *)buffer level:(float *)level bands:(float *)bands beat:(float *)beat {
    vDSP_Length frames = MIN(buffer.frameLength, kFFT);
    if (!buffer.floatChannelData || frames < 32) return;
    float rms = 0;
    vDSP_rmsqv(buffer.floatChannelData[0], 1, &rms, frames);
    *level = MIN(1, rms * 6);

    float *windowed = calloc(kFFT, sizeof(float));
    float *re = calloc(kFFT / 2, sizeof(float));
    float *im = calloc(kFFT / 2, sizeof(float));
    float *mags = calloc(kFFT / 2, sizeof(float));
    vDSP_vmul(buffer.floatChannelData[0], 1, _window, 1, windowed, 1, frames);
    DSPSplitComplex split = { re, im };
    vDSP_ctoz((const DSPComplex *)windowed, 2, &split, 1, kFFT / 2);
    vDSP_fft_zrip(_fft, &split, 1, (vDSP_Length)kFFTLog, kFFTDirection_Forward);
    vDSP_zvabs(&split, 1, mags, 1, kFFT / 2);

    double rate = buffer.format.sampleRate;
    double edges[kBands + 1] = {60, 150, 400, 1000, 2500, 6000, 14000};
    for (NSUInteger b = 0; b < kBands; b++) {
        NSUInteger low = MAX(1, (NSUInteger)(edges[b] / rate * kFFT));
        NSUInteger high = MIN(kFFT / 2 - 1, (NSUInteger)(edges[b + 1] / rate * kFFT));
        float sum = 0;
        for (NSUInteger i = low; i <= high; i++) sum += mags[i];
        float value = high > low ? sum / (high - low + 1) : 0;
        _bandPeaks[b] = MAX(value, _bandPeaks[b] * 0.92f);
        bands[b] = MIN(1, log10f(1 + value) / 3);
    }
    free(windowed); free(re); free(im); free(mags);

    _low = bands[0];
    NSInteger rise = _sinceBeat;
    _sinceBeat++;
    if (_low > _lowPeak * 1.25f && rise > 20) {
        *beat = 1;
        _sinceBeat = 0;
        _lowPeak = _low;
    } else {
        _lowPeak = MAX(_low, _lowPeak * 0.98f);
    }
}

// A Shazam signature over the chunks in the window, through ShazamKit's generator: the fingerprinting
// is Apple's, and the bytes it writes are the same format the discovery service takes.
- (NSData *)signatureFrom:(double)start seconds:(double)seconds {
    SHSignatureGenerator *generator = [SHSignatureGenerator new];
    double end = start + seconds;
    BOOL any = NO;
    NSArray<SGSongChunk *> *chunks;
    @synchronized (_chunks) { chunks = _chunks.copy; }
    for (SGSongChunk *chunk in chunks) {
        double length = chunk.buffer.frameLength / chunk.buffer.format.sampleRate;
        if (chunk.time + length < start || chunk.time > end) continue;
        AVAudioTime *time = [AVAudioTime timeWithSampleTime:(AVAudioFramePosition)llround(chunk.time * chunk.buffer.format.sampleRate)
                                                     atRate:chunk.buffer.format.sampleRate];
        NSError *error = nil;
        if ([generator appendBuffer:chunk.buffer atTime:time error:&error]) any = YES;
    }
    return any ? generator.signature.dataRepresentation : nil;
}

#pragma mark - asking

- (void)tick {
    if (!_running || _paused || _asking) return;
    if (_heardAt < kAskAfter || _heardAt - _lastAsk < kAskEvery) return;
    double seconds = MIN(8, _heardAt);
    double start = MAX(0, _heardAt - seconds);
    [self ask:(SGShazamWindow){ start, seconds }];
}

- (void)ask:(SGShazamWindow)window {
    NSData *signature = [self signatureFrom:window.start seconds:window.seconds];
    if (!signature.length) return;
    _asking = YES;
    _lastAsk = _heardAt;
    if (self.onAsking) self.onAsking(YES);
    __weak typeof(self) weakSelf = self;
    [[SGShazam shared] tagSignature:signature seconds:window.seconds at:window.start done:^(SGSongMatch *match, NSString *problem) {
        typeof(self) self = weakSelf;
        if (!self) return;
        self->_asking = NO;
        if (self.onAsking) self.onAsking(NO);
        if (!match) {
            SGLog(@"song recognition: %@", problem);
            return;
        }
        self->_matched = YES;
        if (self.onMatch) self.onMatch(match);
    }];
}

@end
