#import "Shared/Ambient/SGAmbientEngine.h"
#import "Shared/Ambient/SGAmbient.h"
#import "Shared/Ambient/SGAmbientLibrary.h"
#import "Shared/Player/PlayerState.h"
#import "Core/SGCore.h"
#import <AVFAudio/AVFAudio.h>
#import <math.h>

static const double SGAmbientTick = 0.1;
// Decoded event clips are kept for replay up to this many bytes; past it the least recently played go.
static const unsigned long long SGAmbientClipBudget = 32 * 1024 * 1024;

static void advance(SGAmbientRamp *ramp, double time) {
    if (ramp->length <= 0 || time >= ramp->start + ramp->length) {
        ramp->cur = ramp->to;
        return;
    }
    if (time <= ramp->start) return;
    double t = (time - ramp->start) / ramp->length;
    ramp->cur = ramp->from + (ramp->to - ramp->from) * (float)t;
}

static void rampTo(SGAmbientRamp *ramp, float to, double seconds, double now) {
    ramp->from = ramp->cur;
    ramp->to = to;
    ramp->start = now;
    ramp->length = seconds;
    if (seconds <= 0) ramp->cur = to;
}

static double nowSeconds(void) { return CFAbsoluteTimeGetCurrent(); }

@implementation SGAmbientVoice
@end

@implementation SGAmbientLayer
@end

@implementation SGAmbientEngine {
    dispatch_queue_t _queue;
    dispatch_queue_t _decodeQueue;
    dispatch_queue_t _streamQueue;
    NSMutableArray<SGAmbientLayer *> *_layers;
    NSMutableDictionary<NSString *, SGAmbientLayer *> *_layerByID;
    AVAudioFormat *_stereo;
    AVAudioFormat *_mono;
    AVAudioEngine *_engine;
    AVAudioMixerNode *_mixer;
    AVAudioUnitEffect *_limiter;
    AVAudioEnvironmentNode *_environment;
    BOOL _graphSpatial;
    unsigned long long _graph;
    unsigned long long _epoch;
    NSMutableArray<SGAmbientVoice *> *_voices;
    NSMutableDictionary<NSString *, SGAmbientClip *> *_clips;
    NSMutableArray<NSString *> *_clipOrder;   // the clips, least recently played first
    NSMutableSet<NSString *> *_clipsLoading;
    NSMutableSet<NSString *> *_clipsFailed;
    NSMutableSet<NSString *> *_logged;
    unsigned long long _clipBytes;
    unsigned long long _clock;
    SGAmbientRamp _master;
    SGAmbientRamp _fade;
    float _duck;
    float _duckTarget;
    float _appliedMaster;
    double _lastTick;
    double _lastPoll;
    dispatch_source_t _timer;
    dispatch_source_t _watchdog;
    double _interval;
    BOOL _wanted;
    BOOL _listening;
    BOOL _resumeAfter;
    BOOL _stale;
    unsigned long long _pauseToken;
    unsigned long long _swapToken;
    unsigned long long _restarts;
    double _restartWindow;
    AVAudio3DAngularOrientation _orientation;
    BOOL _running;
    BOOL _spatial;
    BOOL _ducking;
}

+ (instancetype)shared {
    static SGAmbientEngine *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _queue = dispatch_queue_create("pw.chroma.ambient.engine", DISPATCH_QUEUE_SERIAL);
    _decodeQueue = dispatch_queue_create("pw.chroma.ambient.decode", DISPATCH_QUEUE_SERIAL);
    _streamQueue = dispatch_queue_create("pw.chroma.ambient.stream", DISPATCH_QUEUE_SERIAL);
    _layers = [NSMutableArray array];
    _layerByID = [NSMutableDictionary dictionary];
    _voices = [NSMutableArray array];
    _clips = [NSMutableDictionary dictionary];
    _clipOrder = [NSMutableArray array];
    _clipsLoading = [NSMutableSet set];
    _clipsFailed = [NSMutableSet set];
    _logged = [NSMutableSet set];
    _stereo = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:44100 channels:2];
    _mono = [[AVAudioFormat alloc] initStandardFormatWithSampleRate:44100 channels:1];
    _interval = SGAmbientTick;
    _master = (SGAmbientRamp){1, 1, 1, 0, 0};
    _duck = 1;
    _duckTarget = 1;
    [self activateSession];
    [self buildGraph];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(interrupted:) name:AVAudioSessionInterruptionNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(routeChangedNote:) name:AVAudioSessionRouteChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(mediaReset:) name:AVAudioSessionMediaServicesWereResetNotification object:nil];
    return self;
}

- (BOOL)running { return _running; }
- (BOOL)spatial { return _spatial; }
- (BOOL)ducking { return _ducking; }

#pragma mark session and graph

- (void)activateSession {
    @synchronized (self) {
        AVAudioSession *session = AVAudioSession.sharedInstance;
        NSError *error = nil;
        [session setCategory:AVAudioSessionCategoryPlayback mode:AVAudioSessionModeDefault
                     options:AVAudioSessionCategoryOptionMixWithOthers error:&error];
        if (error) SGLog(@"Ambient could not take the audio category: %@", error.localizedDescription);
        [session setActive:YES error:&error];
    }
}

- (BOOL)buildGraph {
    @synchronized (self) {
        if (_engine) return YES;
        _engine = [AVAudioEngine new];
        _mixer = [AVAudioMixerNode new];
        _limiter = [[AVAudioUnitEQ alloc] initWithNumberOfBands:1];
        _environment = [AVAudioEnvironmentNode new];
        [_engine attachNode:_mixer];
        [_engine attachNode:_limiter];
        [_engine attachNode:_environment];
        [_engine connect:_mixer to:_limiter format:nil];
        [_engine connect:_limiter to:_environment format:nil];
        [_engine connect:_environment to:_engine.mainMixerNode format:nil];
        _environment.renderingAlgorithm = AVAudio3DMixingRenderingAlgorithmEqualPowerPanning;
        _graph = _epoch;
        _graphSpatial = NO;
        [self applySpatial];
        [self once:@"graph" message:@"Ambient built its audio graph"];
        return YES;
    }
}

- (void)teardownGraph {
    @synchronized (self) {
        if (!_engine) return;
        for (SGAmbientLayer *layer in [_layers copy]) [self detachLayer:layer];
        for (SGAmbientVoice *voice in _voices) {
            [voice.player stop];
            [_engine detachNode:voice.player];
        }
        [_voices removeAllObjects];
        [_engine stop];
        _engine = nil;
        _mixer = nil;
        _limiter = nil;
        _environment = nil;
        _graph++;
    }
}

- (BOOL)startEngine {
    @synchronized (self) {
        if (!_engine && ![self buildGraph]) return NO;
        if (_running) return YES;
        NSError *error = nil;
        if (![_engine startAndReturnError:&error]) {
            SGLog(@"Ambient could not start: %@", error.localizedDescription);
            return NO;
        }
        _running = YES;
        [self notifyState];
        return YES;
    }
}

- (void)pauseEngine {
    @synchronized (self) {
        if (!_engine) return;
        [_engine pause];
        _running = NO;
        [self notifyState];
    }
}

- (void)restart:(NSString *)why {
    @synchronized (self) {
        double now = nowSeconds();
        if (now - _restartWindow < 1) _restarts++;
        else _restarts = 0;
        _restartWindow = now;
        SGLog(@"Ambient restarting: %@", why);
        _epoch++;
        [self teardownGraph];
        [self activateSession];
        [self buildGraph];
        if (_wanted) [self startEngine];
        [self notifyState];
    }
}

- (void)play {
    @synchronized (self) {
        _wanted = YES;
        [self activateSession];
        [self buildGraph];
        if (![self startEngine]) return;
        for (SGAmbientLayer *layer in _layers) {
            [self startPlayersOf:layer];
            [self feed:layer];
        }
        [self watch];
        [self applyGains];
    }
}

- (void)startWithRetries:(NSUInteger)retries why:(NSString *)why {
    @synchronized (self) {
        if ([self startEngine]) return;
        if (!retries) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), _queue, ^{
            [self startWithRetries:retries - 1 why:why];
        });
    }
}

- (void)watch {
    @synchronized (self) {
        if (_timer) return;
        _timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, _queue);
        dispatch_source_set_timer(_timer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(_interval * NSEC_PER_SEC)),
        (uint64_t)(_interval * NSEC_PER_SEC), (uint64_t)(0.02 * NSEC_PER_SEC));
        __weak typeof(self) weak = self;
        dispatch_source_set_event_handler(_timer, ^{ [weak tick]; });
        dispatch_resume(_timer);
        _lastTick = nowSeconds();
        if (!_watchdog) {
            _watchdog = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, _queue);
            dispatch_source_set_timer(_watchdog, dispatch_time(DISPATCH_TIME_NOW, 5 * NSEC_PER_SEC), 5 * NSEC_PER_SEC, NSEC_PER_SEC);
            dispatch_source_set_event_handler(_watchdog, ^{
                SGAmbientEngine *engine = weak;
                if (!engine) return;
                if (engine->_running && !engine->_engine.isRunning) [engine restart:@"the engine stopped"];
            });
            dispatch_resume(_watchdog);
        }
    }
}

- (void)unwatch {
    @synchronized (self) {
        [self cancelTimer];
        if (_watchdog) { dispatch_source_cancel(_watchdog); _watchdog = nil; }
    }
}

- (void)cancelTimer {
    @synchronized (self) {
        if (!_timer) return;
        dispatch_source_cancel(_timer);
        _timer = nil;
    }
}

- (void)retime {
    @synchronized (self) {
        _lastTick = nowSeconds();
        _lastPoll = _lastTick;
        if (!_timer) return;
        dispatch_source_set_timer(_timer, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(_interval * NSEC_PER_SEC)),
        (uint64_t)(_interval * NSEC_PER_SEC), (uint64_t)(0.02 * NSEC_PER_SEC));
    }
}

- (void)pauseWithFade:(double)seconds {
    @synchronized (self) {
        _wanted = NO;
        unsigned long long token = ++_pauseToken;
        [self setMaster:0 ramp:seconds];
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((seconds + 0.05) * NSEC_PER_SEC)), _queue, ^{
            @synchronized (self) {
                if (token != self->_pauseToken) return;
                for (SGAmbientLayer *layer in self->_layers) [(AVAudioPlayerNode *)layer.a pause];
                [self pauseEngine];
                [self setMaster:1 ramp:0];
            }
        });
    }
}

- (void)shutdown {
    @synchronized (self) {
        _wanted = NO;
        [self unwatch];
        [self teardownGraph];
        [AVAudioSession.sharedInstance setActive:NO withOptions:AVAudioSessionSetActiveOptionNotifyOthersOnDeactivation error:nil];
        _running = NO;
    }
}

#pragma mark layers and gain

- (SGAmbientLayer *)layerFor:(NSString *)soundID {
    if (!soundID.length) return nil;
    @synchronized (self) {
        SGAmbientLayer *layer = _layerByID[soundID];
        if (layer) return layer;
        layer = [SGAmbientLayer new];
        layer.identifier = soundID;
        layer.ramp = (SGAmbientRamp){1, 1, 1, 0, 0};
        layer.gain = 1;
        layer.applied = 1;
        _layerByID[soundID] = layer;
        [_layers addObject:layer];
        return layer;
    }
}

- (void)setVolume:(float)volume forSound:(NSString *)soundID ramp:(double)seconds {
    @synchronized (self) {
        SGAmbientLayer *layer = [self layerFor:soundID];
        if (!layer) return;
        layer.gain = MAX(0, MIN(1, volume));
        SGAmbientRamp ramp = layer.ramp;
        rampTo(&ramp, layer.gain, seconds, nowSeconds());
        layer.ramp = ramp;
        if (seconds <= 0) [self applyGain:layer];
        [self attachLayer:layer];
    }
}

- (void)setVolume:(float)volume forSoundID:(NSString *)soundID ramp:(double)seconds {
    @synchronized (self) {
        [self setVolume:volume forSound:soundID ramp:seconds];
    }
}

- (void)silenceAllExcept:(NSSet<NSString *> *)soundIDs ramp:(double)seconds {
    @synchronized (self) {
        for (SGAmbientLayer *layer in _layers) {
            if ([soundIDs containsObject:layer.identifier]) continue;
            layer.gain = 0;
            SGAmbientRamp ramp = layer.ramp;
            rampTo(&ramp, 0, seconds, nowSeconds());
            layer.ramp = ramp;
            if (seconds <= 0) [self applyGain:layer];
        }
    }
}

- (void)setLevel:(float)level ofLayer:(SGAmbientLayer *)layer ramp:(double)seconds {
    @synchronized (self) {
        if (!layer) return;
        layer.gain = MAX(0, MIN(1, level));
        SGAmbientRamp ramp = layer.ramp;
        rampTo(&ramp, layer.gain, seconds, nowSeconds());
        layer.ramp = ramp;
        if (seconds <= 0) [self applyGain:layer];
    }
}

- (void)setMaster:(float)volume ramp:(double)seconds {
    @synchronized (self) {
        float value = MAX(0, MIN(1, volume));
        rampTo(&_master, value, seconds, nowSeconds());
        if (seconds <= 0) {
            _appliedMaster = value;
            _mixer.outputVolume = value * _duck;
        }
    }
}

- (void)applyGain:(SGAmbientLayer *)layer {
    @synchronized (self) {
        layer.applied = layer.ramp.cur;
        AVAudioPlayerNode *player = (AVAudioPlayerNode *)layer.a;
        player.volume = layer.ramp.cur;
    }
}

- (void)applyGains {
    @synchronized (self) {
        for (SGAmbientLayer *layer in _layers) [self applyGain:layer];
        _mixer.outputVolume = _master.cur * _duck;
    }
}

#pragma mark a layer's stream

- (void)attachLayer:(SGAmbientLayer *)layer {
    @synchronized (self) {
        if (!layer || !_engine) return;
        unsigned long long token = ++layer.attachToken;
        if (!layer.a) {
            AVAudioPlayerNode *player = [AVAudioPlayerNode new];
            [_engine attachNode:player];
            [_engine connect:player to:_mixer format:_stereo];
            layer.a = player;
        }
        if (!layer.b) {
            AVAudioPlayerNode *player = [AVAudioPlayerNode new];
            [_engine attachNode:player];
            [_engine connect:player to:_mixer format:_stereo];
            layer.b = player;
        }
        SGAmbientCatalogSound *sound = [[SGAmbientLibrary shared] soundWithID:layer.identifier];
        layer.bedName = sound.bed.name;
        layer.generated = sound.generated;
        if (sound.generated) {
            [self startPlayersOf:layer];
            return;
        }
        if (!layer.stream && sound.bed) {
            NSString *why = nil;
            layer.stream = [SGAmbientStream streamOf:sound.bed frames:sound.bed.frames why:&why];
            if (!layer.stream) {
                layer.missing = YES;
                SGLog(@"Ambient sound %@: bed %@ %@", layer.identifier, sound.bed.name, why ?: @"cannot be read");
                return;
            }
            [layer.stream bakeHead];
        }
        layer.missing = NO;
        [self startPlayersOf:layer];
        [self feed:layer];
        if (token != layer.attachToken) return;
    }
}

- (void)startPlayersOf:(SGAmbientLayer *)layer {
    @synchronized (self) {
        if (layer.a && !((AVAudioPlayerNode *)layer.a).isPlaying) [(AVAudioPlayerNode *)layer.a play];
        if (layer.b && !((AVAudioPlayerNode *)layer.b).isPlaying) [(AVAudioPlayerNode *)layer.b play];
    }
}

- (void)feed:(SGAmbientLayer *)layer {
    @synchronized (self) {
        // Two buffers in flight: the player has the next one ready before this one ends, and the
        // completion is what paces the read against playback instead of filling memory.
        if (!layer || !layer.stream || !_running || layer.queued >= 2) return;
        unsigned long long generation = layer.generation;
        AVAudioPCMBuffer *buffer = [layer.stream nextChunk:4096];
        if (!buffer) {
            NSString *why = nil;
            if (![layer.stream rewindTo:0 why:&why]) {
                layer.missing = YES;
                return;
            }
            buffer = [layer.stream nextChunk:4096];
        }
        if (!buffer) return;
        layer.queued++;
        __weak typeof(self) weak = self;
        [(AVAudioPlayerNode *)layer.a scheduleBuffer:buffer completionHandler:^{
            typeof(self) self = weak;
            if (!self) return;
            dispatch_async(self->_queue, ^{
                @synchronized (self) {
                    layer.queued--;
                    if (layer.generation == generation) [self feed:layer];
                }
            });
        }];
    }
}

- (void)schedule:(AVAudioPCMBuffer *)buffer on:(AVAudioPlayerNode *)player token:(unsigned long long)token {
    @synchronized (self) {
        if (!buffer || !player) return;
        (void)token;   // the completion is only a wake-up; -feed: checks the generation itself
        __weak typeof(self) weak = self;
        [player scheduleBuffer:buffer completionHandler:^{
            typeof(self) self = weak;
            if (self) dispatch_async(self->_queue, ^{ [self planEvents:nil]; });
        }];
    }
}

- (void)closeStreamOf:(SGAmbientLayer *)layer {
    @synchronized (self) {
        [layer.stream close];
        layer.stream = nil;
        layer.feeding = NO;
    }
}

- (void)detachLayer:(SGAmbientLayer *)layer {
    @synchronized (self) {
        [self closeStreamOf:layer];
        if (layer.a) {
            [(AVAudioPlayerNode *)layer.a stop];
            [_engine disconnectNodeOutput:layer.a];
            [_engine detachNode:layer.a];
            layer.a = nil;
        }
        if (layer.b) {
            [(AVAudioPlayerNode *)layer.b stop];
            [_engine disconnectNodeOutput:layer.b];
            [_engine detachNode:layer.b];
            layer.b = nil;
        }
    }
}

- (void)releaseLayer:(SGAmbientLayer *)layer {
    @synchronized (self) {
        if (!layer) return;
        [self detachLayer:layer];
        @synchronized (self) {
            [_layers removeObject:layer];
            if (_layerByID[layer.identifier] == layer) [_layerByID removeObjectForKey:layer.identifier];
        }
    }
}

- (void)reloadSounds {
    @synchronized (self) {
        for (SGAmbientLayer *layer in [_layers copy]) [self releaseLayer:layer];
        [self play];
    }
}

- (void)dropIdle {
    @synchronized (self) {
        for (SGAmbientLayer *layer in [_layers copy]) {
            if (layer.gain > 0.001 || layer.queued > 0) continue;
            [self releaseLayer:layer];
        }
    }
}

#pragma mark events and voices

- (SGAmbientVoice *)freeVoice {
    @synchronized (self) {
        for (SGAmbientVoice *voice in _voices) if (!voice.busy) return voice;
        SGAmbientVoice *voice = [SGAmbientVoice new];
        voice.player = [AVAudioPlayerNode new];
        [_engine attachNode:voice.player];
        [_engine connect:voice.player to:_mixer format:_stereo];
        [_voices addObject:voice];
        return voice;
    }
}

- (void)planEvents:(SGAmbientLayer *)layer {
    @synchronized (self) {
        double time = nowSeconds();
        for (SGAmbientLayer *each in _layers) {
            if (!each.eventToken) continue;
            SGAmbientCatalogSound *sound = [[SGAmbientLibrary shared] soundWithID:each.identifier];
            if (sound.eventRate <= 0 || !sound.events.count) continue;
            double gap = 1.0 / sound.eventRate;
            if (time - each.busyUntil < gap) continue;
            if ((double)arc4random_uniform(1000) / 1000.0 > 0.35) continue;
            each.busyUntil = time;
            [self fireEvent:each];
        }
    }
}

- (void)fireEvent:(SGAmbientLayer *)layer {
    @synchronized (self) {
        SGAmbientCatalogSound *sound = [[SGAmbientLibrary shared] soundWithID:layer.identifier];
        if (!sound.events.count) return;
        NSDictionary *event = sound.events[arc4random_uniform((uint32_t)sound.events.count)];
        SGAmbientFile *file = event[@"file"];
        SGAmbientClip *clip = _clips[file.name];
        if (!clip) {
            [self loadClip:file];
            return;
        }
        [_clipOrder removeObject:file.name];
        [_clipOrder addObject:file.name];
        SGAmbientVoice *voice = [self freeVoice];
        if (!voice) return;
        voice.busy = YES;
        voice.clipName = file.name;
        voice.player.volume = [event[@"gain"] floatValue];
        __weak typeof(self) weak = self;
        [voice.player scheduleBuffer:clip.buffer completionHandler:^{
            typeof(self) self = weak;
            if (!self) return;
            dispatch_async(self->_queue, ^{
                @synchronized (self) { voice.busy = NO; voice.clipName = nil; }
            });
        }];
        [voice.player play];
    }
}

- (void)prefetchEventsOf:(SGAmbientLayer *)layer {
    @synchronized (self) {
        SGAmbientCatalogSound *sound = [[SGAmbientLibrary shared] soundWithID:layer.identifier];
        for (NSDictionary *event in sound.events) [self loadClip:event[@"file"]];
    }
}

- (void)loadClip:(SGAmbientFile *)file {
    @synchronized (self) {
        if (!file.name.length || _clips[file.name] || [_clipsLoading containsObject:file.name] || [_clipsFailed containsObject:file.name]) return;
        [_clipsLoading addObject:file.name];
        dispatch_async(_decodeQueue, ^{
            NSString *why = nil;
            SGAmbientStream *stream = [SGAmbientStream streamOf:file frames:file.frames why:&why];
            if (!stream) {
                dispatch_async(self->_queue, ^{
                    @synchronized (self) {
                        [self->_clipsFailed addObject:file.name];
                        [self->_clipsLoading removeObject:file.name];
                    }
                });
                return;
            }
            AVAudioPCMBuffer *buffer = [stream nextChunk:(unsigned int)MIN(file.frames ?: 44100, 44100 * 8)];
            [stream close];
            dispatch_async(self->_queue, ^{
                @synchronized (self) {
                    [self->_clipsLoading removeObject:file.name];
                    if (!buffer) { [self->_clipsFailed addObject:file.name]; return; }
                    SGAmbientClip *clip = [SGAmbientClip new];
                    clip.buffer = buffer;
                    clip.used = buffer.frameLength;
                    clip.bytes = buffer.frameLength * buffer.format.streamDescription->mBytesPerFrame;
                    self->_clipBytes += clip.bytes;
                    self->_clips[file.name] = clip;
                    [self->_clipOrder addObject:file.name];
                    [self evictClips];
                }
            });
        });
    }
}

// Keeps the decoded event clips under the budget: the least recently played go first, and never one
// a busy voice is playing. Called under the lock, after a new clip lands.
- (void)evictClips {
    if (_clipBytes <= SGAmbientClipBudget) return;
    NSMutableSet<NSString *> *playing = [NSMutableSet set];
    for (SGAmbientVoice *voice in _voices) if (voice.busy && voice.clipName) [playing addObject:voice.clipName];
    for (NSString *name in [_clipOrder copy]) {
        if (_clipBytes <= SGAmbientClipBudget) break;
        if ([playing containsObject:name]) continue;
        SGAmbientClip *clip = _clips[name];
        if (clip) _clipBytes -= clip.bytes;
        [_clips removeObjectForKey:name];
        [_clipOrder removeObject:name];
    }
}

#pragma mark ducking and spatial

- (void)updateListening {
    @synchronized (self) {
        SPTPlayerState *state = SGPlayerState();
        BOOL podcast = [NSStringFromClass(state.track.class) containsString:@"Episode"]
        || [SGURIString(state.track.URI) containsString:@":episode:"];
        BOOL music = state.isPlaying && !podcast;
        if (_ducking) {
            _duckTarget = music ? 0.45 : 1;
            if (podcast && SGFlag(SGKeyAmbientPodcastPause, NO)) _duckTarget = 0;
        } else {
            _duckTarget = 1;
        }
    }
}

- (void)listen:(BOOL)listen {
    @synchronized (self) {
        _listening = listen;
        [self updateListening];
    }
}

- (void)pollDuck:(double)time {
    @synchronized (self) {
        if (time - _lastPoll < 0.25) return;
        _lastPoll = time;
        [self updateListening];
        float step = _duckTarget < _duck ? 0.08 : 0.04;
        _duck += (_duckTarget - _duck) * step;
        if (fabs(_duck - _duckTarget) < 0.002) _duck = _duckTarget;
        _mixer.outputVolume = _master.cur * _duck;
    }
}

- (void)setDucking:(BOOL)ducking {
    @synchronized (self) {
        _ducking = ducking;
        [self listen:ducking];
    }
}

- (void)setSpatial:(BOOL)spatial {
    @synchronized (self) {
        _spatial = spatial;
        [self applySpatial];
    }
}

- (void)applySpatial {
    @synchronized (self) {
        if (!_environment) return;
        _environment.renderingAlgorithm = _spatial ? AVAudio3DMixingRenderingAlgorithmHRTF : AVAudio3DMixingRenderingAlgorithmEqualPowerPanning;
        _graphSpatial = _spatial;
        for (SGAmbientLayer *layer in _layers) {
            ((AVAudioPlayerNode *)layer.a).renderingAlgorithm = _environment.renderingAlgorithm;
            ((AVAudioPlayerNode *)layer.b).renderingAlgorithm = _environment.renderingAlgorithm;
        }
    }
}

- (void)setListenerYaw:(float)yaw pitch:(float)pitch roll:(float)roll {
    @synchronized (self) {
        _orientation.yaw = yaw;
        _orientation.pitch = pitch;
        _orientation.roll = roll;
        if (_environment) _environment.listenerAngularOrientation = _orientation;
    }
}

#pragma mark the tick

- (void)tick {
    @synchronized (self) {
        double time = nowSeconds();
        _lastTick = time;
        _clock++;
        advance(&_master, time);
        _appliedMaster = _master.cur;
        for (SGAmbientLayer *layer in _layers) {
            SGAmbientRamp ramp = layer.ramp;
            advance(&ramp, time);
            layer.ramp = ramp;
            if (layer.applied != layer.ramp.cur) [self applyGain:layer];
        }
        [self pollDuck:time];
        [self planEvents:nil];
        if (![self moving] && _mixer.outputVolume == 0 && !_wanted) [self cancelTimer];
    }
}

- (BOOL)moving {
    @synchronized (self) {
        if (_master.cur != _master.to || _duck != _duckTarget) return YES;
        for (SGAmbientLayer *layer in _layers) if (layer.ramp.cur != layer.ramp.to) return YES;
        return NO;
    }
}

#pragma mark noise

- (AVAudioNode *)noiseNode:(NSString *)kind {
    @synchronized (self) {
        AVAudioPlayerNode *player = [AVAudioPlayerNode new];
        [_engine attachNode:player];
        [_engine connect:player to:_mixer format:_stereo];
        AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:_stereo frameCapacity:44100 * 4];
        buffer.frameLength = buffer.frameCapacity;
        BOOL brown = [kind containsString:@"brown"];
        float last = 0;
        for (AVAudioChannelCount channel = 0; channel < buffer.format.channelCount; channel++) {
            float *samples = buffer.floatChannelData[channel];
            last = 0;
            for (AVAudioFrameCount frame = 0; frame < buffer.frameLength; frame++) {
                float white = (float)arc4random_uniform(2001) / 1000.0f - 1;
                if (brown) {
                    last = (last + 0.02f * white) / 1.02f;
                    samples[frame] = last * 3.5f;
                } else {
                    samples[frame] = white * 0.25f;
                }
            }
        }
        [player scheduleBuffer:buffer atTime:nil options:AVAudioPlayerNodeBufferLoops completionHandler:nil];
        [player play];
        return player;
    }
}

#pragma mark housekeeping

- (void)once:(NSString *)key message:(NSString *)message {
    @synchronized (self) {
        if (!key.length || [_logged containsObject:key]) return;
        [_logged addObject:key];
        SGLog(@"%@", message);
    }
}

- (void)notifyState {
    [NSNotificationCenter.defaultCenter postNotificationName:SGAmbientEngineDidChangeNotification object:self];
}

- (void)interrupted:(NSNotification *)note {
    NSUInteger type = [note.userInfo[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue];
    NSUInteger options = [note.userInfo[AVAudioSessionInterruptionOptionKey] unsignedIntegerValue];
    [self interruption:type options:options];
}

- (void)interruption:(NSUInteger)type options:(NSUInteger)options {
    @synchronized (self) {
        if (type == AVAudioSessionInterruptionTypeBegan) {
            _resumeAfter = _running;
            [self pauseEngine];
        } else if (_wanted || _resumeAfter) {
            if (options & AVAudioSessionInterruptionOptionShouldResume) [self restart:@"the interruption ended"];
            else [self play];
        }
    }
}

- (void)routeChangedNote:(NSNotification *)note {
    NSUInteger reason = [note.userInfo[AVAudioSessionRouteChangeReasonKey] unsignedIntegerValue];
    [self routeChanged:reason leftHeadphones:reason == AVAudioSessionRouteChangeReasonOldDeviceUnavailable];
}

- (void)routeChanged:(NSUInteger)reason leftHeadphones:(BOOL)left {
    @synchronized (self) {
        if (!left) return;
        [self once:@"route" message:@"Ambient: the output changed, restarting the graph"];
        [self restart:left ? @"the headphones left" : @"the route changed"];
    }
}

- (void)mediaReset:(NSNotification *)note {
    [self restart:@"the media service was reset"];
}

- (void)reconfigure:(NSDictionary *)info {
    [self interruption:[info[AVAudioSessionInterruptionTypeKey] unsignedIntegerValue]
                options:[info[AVAudioSessionInterruptionOptionKey] unsignedIntegerValue]];
}

@end
