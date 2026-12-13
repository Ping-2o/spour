#import <Accelerate/Accelerate.h>
#import "Core/SGCore.h"
#import "SGWaveSync.h"

static const NSUInteger kSyncFFTLog = 10;
static const NSUInteger kSyncFFT = 1 << kSyncFFTLog;
enum { kHistory = 1000, kSeeds = 4 };

@implementation SGWaveSync {
    dispatch_queue_t _queue;
    double _sampleRate;
    double _origin;
    long long _samples;
    long long _frames;
    long long _historyFrom;
    float _pending[kHistory][3];
    NSData *_wave;
    int _waveCount;
    BOOL _due;
    SGWaveSeed _seeds[kSeeds];
    int _seedCount;
    BOOL _stopped;
    BOOL _continuous;
    BOOL _matching;
    FFTSetup _fft;
    float *_window;
    void (^_onEstimate)(double, double);
}

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _queue = dispatch_queue_create("spotifyglass.wave-sync", DISPATCH_QUEUE_SERIAL);
    _stopped = YES;
    _fft = vDSP_create_fftsetup((vDSP_Length)kSyncFFTLog, kFFTRadix2);
    _window = calloc(kSyncFFT, sizeof(float));
    vDSP_hann_window(_window, kSyncFFT, vDSP_HANN_NORM);
    return self;
}

- (void)dealloc {
    if (_fft) vDSP_destroy_fftsetup(_fft);
    free(_window);
}

- (void)setContinuous:(BOOL)continuous { _continuous = continuous; }
- (BOOL)continuous { return _continuous; }
- (void)setMatching:(BOOL)matching { _matching = matching; }
- (void)setOnEstimate:(void (^)(double, double))onEstimate { _onEstimate = onEstimate; }
- (void (^)(double, double))onEstimate { return _onEstimate; }

- (double)frameTime:(NSInteger)frame {
    return _sampleRate > 0 ? _origin + frame / _sampleRate : _origin;
}

- (const float *)frame:(NSInteger)frame {
    if (!_frames) return nil;
    NSInteger absolute = (NSInteger)_frames + frame;
    if (absolute < 0) absolute = 0;
    return _pending[absolute % kHistory];
}

- (void)start {
    _stopped = NO;
    _due = YES;
}

- (void)stop {
    _stopped = YES;
    _seedCount = 0;
}

- (void)followTrack:(NSData *)wave ready:(void (^)(BOOL))ready {
    _wave = [wave copy];
    _waveCount = (int)(wave.length / (3 * sizeof(float)));
    if (ready) ready(_waveCount > 0);
}

- (void)take:(NSData *)audio rate:(double)rate at:(double)time {
    if (!audio.length) return;
    NSMutableData *floats = [NSMutableData dataWithLength:audio.length];
    [audio getBytes:floats.mutableBytes length:audio.length];
    [self addSamples:floats.bytes count:audio.length / sizeof(float) rate:rate at:time];
}

- (void)addSamples:(const float *)samples count:(NSUInteger)count rate:(double)rate at:(double)time {
    if (!samples || !count) return;
    float *copy = malloc(count * sizeof(float));
    memcpy(copy, samples, count * sizeof(float));
    dispatch_async(_queue, ^{ [self consume:copy count:count rate:rate at:time]; free(copy); });
}

- (void)consume:(const float *)samples count:(NSUInteger)count rate:(double)rate at:(double)time {
    if (_sampleRate <= 0 || fabs(_sampleRate - rate) > 1) {
        _sampleRate = rate;
        _origin = time;
        _samples = 0;
    }
    _samples += count;
    NSUInteger hop = kSyncFFT;
    for (NSUInteger offset = 0; offset + hop <= count; offset += hop) {
        float bands[3] = {0};
        [self bandsOf:samples + offset into:bands];
        _pending[_frames % kHistory][0] = bands[0];
        _pending[_frames % kHistory][1] = bands[1];
        _pending[_frames % kHistory][2] = bands[2];
        _frames++;
        if (_frames > (long long)kHistory) _historyFrom = (_historyFrom + 1) % kHistory;
        [self estimate];
    }
}

- (void)bandsOf:(const float *)samples into:(float *)bands {
    float *windowed = calloc(kSyncFFT, sizeof(float));
    float *re = calloc(kSyncFFT / 2, sizeof(float));
    float *im = calloc(kSyncFFT / 2, sizeof(float));
    float *mags = calloc(kSyncFFT / 2, sizeof(float));
    vDSP_vmul(samples, 1, _window, 1, windowed, 1, kSyncFFT);
    DSPSplitComplex split = { re, im };
    vDSP_ctoz((const DSPComplex *)windowed, 2, &split, 1, kSyncFFT / 2);
    vDSP_fft_zrip(_fft, &split, 1, (vDSP_Length)kSyncFFTLog, kFFTDirection_Forward);
    vDSP_zvabs(&split, 1, mags, 1, kSyncFFT / 2);
    double edges[4] = {40, 400, 2000, 12000};
    for (NSUInteger b = 0; b < 3; b++) {
        NSUInteger low = MAX(1, (NSUInteger)(edges[b] / _sampleRate * kSyncFFT));
        NSUInteger high = MIN(kSyncFFT / 2 - 1, (NSUInteger)(edges[b + 1] / _sampleRate * kSyncFFT));
        float sum = 0;
        for (NSUInteger i = low; i <= high; i++) sum += mags[i];
        bands[b] = high > low ? log10f(1 + sum / (high - low + 1)) : 0;
    }
    free(windowed); free(re); free(im); free(mags);
}

// The provable part: a seed says where the song was at a time, and the position advances with the
// clock. The waveform correlation Chroma layers on top (positions, weights, leash) is not readable
// from the metadata, so the confidence falls off with the seed's spread and the time since it was set.
- (void)estimate {
    if (_stopped || !_seedCount) return;
    SGWaveSeed seed = _seeds[0];
    double now = [self frameTime:_frames - 1];
    double position = seed.positions[0] + (now - seed.time);
    double age = MAX(0, now - seed.time);
    double confidence = 1 / (1 + MAX(0, seed.sd) + age / 30);
    _due = NO;
    if (_continuous || _matching) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (self->_onEstimate) self->_onEstimate(position, confidence);
        });
    }
}

- (void)apply:(SGWaveSeed)seed {
    _seeds[0] = seed;
    if (_seedCount == 0) _seedCount = 1;
    _due = YES;
}

- (void)seed:(NSArray<NSNumber *> *)positions weights:(NSArray<NSNumber *> *)weights at:(double)time
          sd:(double)sd mix:(double)mix leash:(double)leash {
    SGWaveSeed seed = {0};
    seed.time = time;
    seed.sd = sd;
    seed.mix = mix;
    seed.leash = leash;
    seed.count = (int)MIN(8, MIN(positions.count, weights.count));
    for (int i = 0; i < seed.count; i++) {
        seed.positions[i] = positions[i].doubleValue;
        seed.weights[i] = weights[i].doubleValue;
    }
    [self apply:seed];
}

@end
