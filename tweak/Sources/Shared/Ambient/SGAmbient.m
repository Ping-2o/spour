#import "Shared/Ambient/SGAmbient.h"
#import "Shared/Ambient/SGAmbientEngine.h"
#import "Shared/Ambient/SGAmbientLibrary.h"
#import "Shared/Ambient/SGAmbientScene.h"
#import "Core/SGCore.h"
#import <MediaPlayer/MediaPlayer.h>
#import <AVFoundation/AVFoundation.h>
#include <stdlib.h>

NSNotificationName const SGAmbientDidChangeNotification = @"spotifyglass.ambient.didChange";
NSNotificationName const SGAmbientLibraryDidChangeNotification = @"spotifyglass.ambient.libraryDidChange";
NSNotificationName const SGAmbientEngineDidChangeNotification = @"spotifyglass.ambient.engineDidChange";
NSNotificationName const SGAmbientOpenNotification = @"spotifyglass.ambient.open";

static const NSInteger kTimerChoices[] = {0, 15, 30, 45, 60, 90, 120};
static const NSInteger kTimerChoiceCount = sizeof kTimerChoices / sizeof kTimerChoices[0];
static const float kLevelScale[] = {0.55f, 1.0f, 1.5f};

@implementation SGAmbient {
    NSString *_sceneID;
    NSMutableDictionary<NSString *, NSNumber *> *_volumes;
    NSMutableDictionary<NSString *, NSNumber *> *_last;
    NSMutableSet<NSString *> *_sent;
    NSTimer *_timer;
    NSTimer *_fadeTimer;
    BOOL _musicWasPlaying;
    BOOL _commanding;
    BOOL _timerFading;
    UIImage *_artwork;
    NSString *_artworkFor;
    BOOL _playing;
    BOOL _started;
    BOOL _spatial;
    float _musicVolume;
    float _ambientVolume;
    NSInteger _scene;
    NSInteger _level;
    NSInteger _front;
    NSDate *_timerEnd;
    SGAmbientMix _mix;
}

+ (instancetype)shared {
    static SGAmbient *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (instancetype)init {
    if (!(self = [super init])) return nil;
    _volumes = [NSMutableDictionary dictionary];
    _last = [NSMutableDictionary dictionary];
    _sent = [NSMutableSet set];
    _musicVolume = 1;
    _ambientVolume = 0.7;
    [self restore];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(libraryChanged) name:SGAmbientLibraryDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(engineChanged) name:SGAmbientEngineDidChangeNotification object:nil];
    SGAddPlayerStateObserver(self);
    [self commands];
    return self;
}

#pragma mark reads

- (NSInteger)scene { return _scene; }
- (NSInteger)level { return _level; }
- (SGAmbientMix)mix { return _mix; }
- (BOOL)playing { return _playing; }
- (BOOL)started { return _started; }
- (NSInteger)front { return _front; }
- (float)musicVolume { return _musicVolume; }
- (float)ambientVolume { return _ambientVolume; }
- (BOOL)spatial { return _spatial; }
- (NSDate *)timerEnd { return _timerEnd; }
- (NSDictionary<NSString *, NSNumber *> *)volumes { return [_volumes copy]; }

- (SGAmbientCatalogScene *)catalogScene {
    NSArray<SGAmbientCatalogScene *> *scenes = [SGAmbientLibrary shared].scenes;
    if (!scenes.count) return nil;
    NSInteger index = MIN(MAX(0, _scene), (NSInteger)scenes.count - 1);
    return scenes[index];
}

- (NSString *)title {
    return [self catalogScene].name ?: @"My mix";
}

- (NSString *)line {
    NSArray<NSString *> *names = [self activeNames:0];
    if (!names.count) return @"Nothing playing";
    NSMutableArray *words = [NSMutableArray array];
    for (NSString *soundID in names) {
        SGAmbientCatalogSound *sound = [[SGAmbientLibrary shared] soundWithID:soundID];
        [words addObject:sound.name ?: soundID];
        if (words.count == 3) break;
    }
    return [words componentsJoinedByString:@" · "];
}

- (NSArray<NSString *> *)activeNames:(NSUInteger)mask {
    NSMutableArray *names = [NSMutableArray array];
    for (NSString *soundID in _volumes) {
        if ([_volumes[soundID] floatValue] <= 0.001) continue;
        [names addObject:soundID];
    }
    [names sortUsingSelector:@selector(compare:)];
    if (!mask) return names;
    NSMutableArray *filtered = [NSMutableArray array];
    for (NSUInteger i = 0; i < names.count && i < 9; i++) if (mask & (1u << i)) [filtered addObject:names[i]];
    return filtered;
}

- (NSInteger)leadingPlace { return _front; }

- (float)volumeOfSound:(NSString *)soundID {
    return soundID.length ? [_volumes[soundID] floatValue] : 0;
}

#pragma mark state

- (void)restore {
    NSDictionary *state = [[NSUserDefaults standardUserDefaults] dictionaryForKey:SGKeyAmbientState];
    if (![state isKindOfClass:NSDictionary.class]) return;
    [_volumes removeAllObjects];
    _scene = [state[@"scene"] integerValue];
    _level = MIN(2, MAX(0, [state[@"level"] integerValue]));
    _front = [state[@"front"] integerValue];
    _musicVolume = state[@"music"] ? [state[@"music"] floatValue] : 1;
    _ambientVolume = state[@"ambient"] ? [state[@"ambient"] floatValue] : 0.7f;
    _spatial = [state[@"spatial"] boolValue];
    _playing = [state[@"playing"] boolValue];
    if ([state[@"volumes"] isKindOfClass:NSDictionary.class]) {
        for (NSString *soundID in state[@"volumes"]) {
            NSNumber *volume = state[@"volumes"][soundID];
            if ([volume isKindOfClass:NSNumber.class]) _volumes[soundID] = volume;
        }
    }
    double end = [state[@"timer"] doubleValue];
    if (end > NSDate.date.timeIntervalSince1970) _timerEnd = [NSDate dateWithTimeIntervalSince1970:end];
    [self settleScene];
    if (_playing) [self startIfNeeded];
}

- (void)store {
    NSMutableDictionary *state = [NSMutableDictionary dictionaryWithDictionary:@{
        @"scene": @(_scene),
        @"level": @(_level),
        @"front": @(_front),
        @"volumes": _volumes ?: @{},
        @"music": @(_musicVolume),
        @"ambient": @(_ambientVolume),
        @"spatial": @(_spatial),
        @"playing": @(_playing),
        @"timer": _timerEnd ? @(_timerEnd.timeIntervalSince1970) : @0,
    }];
    [[NSUserDefaults standardUserDefaults] setObject:state forKey:SGKeyAmbientState];
}

- (NSDictionary *)scaled:(NSDictionary<NSString *, NSNumber *> *)volumes {
    NSMutableDictionary *scaled = [NSMutableDictionary dictionary];
    float scale = kLevelScale[MIN(2, MAX(0, _level))];
    [volumes enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSNumber *value, BOOL *stop) {
        scaled[key] = @(MIN(1, value.floatValue * scale));
    }];
    return scaled;
}

- (void)takeVolumes:(NSDictionary<NSString *, NSNumber *> *)volumes {
    [_volumes removeAllObjects];
    [volumes enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSNumber *value, BOOL *stop) {
        if ([value isKindOfClass:NSNumber.class]) _volumes[key] = @(MAX(0, MIN(1, value.floatValue)));
    }];
}

- (void)settleScene {
    SGAmbientCatalogScene *scene = [self catalogScene];
    if (!scene) return;
    _sceneID = scene.identifier;
    for (NSString *soundID in scene.volumes) {
        if (!_volumes[soundID] || [_volumes[soundID] floatValue] <= 0.001) _volumes[soundID] = scene.volumes[soundID];
    }
    NSMutableArray<NSString *> *slots = [NSMutableArray array];
    for (SGAmbientCatalogSound *sound in [SGAmbientLibrary shared].sounds) if (_volumes[sound.identifier]) [slots addObject:sound.identifier];
    for (NSUInteger i = 0; i < 9; i++) _mix.v[i] = i < slots.count ? [_volumes[slots[i]] floatValue] : 0;
}

- (void)changed {
    if (_commanding) return;
    _commanding = YES;
    [self settleScene];
    [self store];
    [self apply];
    [[SGAmbientScene shared] setMix:_mix];
    [[SGAmbientScene shared] setPlaying:_playing];
    [self updateNowPlaying];
    [NSNotificationCenter.defaultCenter postNotificationName:SGAmbientDidChangeNotification object:self];
    _commanding = NO;
}

- (void)apply {
    SGAmbientEngine *engine = [SGAmbientEngine shared];
    if (!SGEnabled(SGKeyAmbient)) return;
    [engine setSpatial:_spatial];
    [engine setDucking:SGFlag(SGKeyAmbientDuck, NO)];
    [engine setMaster:_ambientVolume * kLevelScale[MIN(2, MAX(0, _level))] ramp:0.3];
    NSMutableSet *active = [NSMutableSet set];
    for (NSString *soundID in _volumes) {
        float volume = [_volumes[soundID] floatValue];
        if (volume <= 0.001) continue;
        [active addObject:soundID];
        [engine setVolume:volume forSound:soundID ramp:0.3];
        _last[soundID] = @(volume);
        [_sent addObject:soundID];
    }
    [engine silenceAllExcept:active ramp:0.4];
}

#pragma mark actions

- (void)selectScene:(NSInteger)index {
    NSInteger count = [SGAmbientLibrary shared].scenes.count;
    if (!count) return;
    _scene = ((index % count) + count) % count;
    _front = _scene;
    _volumes = [NSMutableDictionary dictionary];
    [self settleScene];
    [self changed];
}

- (void)stepScene:(NSInteger)step {
    [self selectScene:_scene + (step ?: 1)];
}

- (void)setLevel:(SGAmbientLevel)level {
    _level = MIN(2, MAX(0, level));
    [self changed];
}

- (void)setVolume:(float)volume ofSound:(NSString *)soundID {
    if (!soundID.length) return;
    _volumes[soundID] = @(MAX(0, MIN(1, volume)));
    [self changed];
}

- (void)toggleSound:(NSString *)soundID {
    if (!soundID.length) return;
    if ([_volumes[soundID] floatValue] > 0.001) [_volumes removeObjectForKey:soundID];
    else _volumes[soundID] = @(0.6);
    [self changed];
}

- (void)setAmbientVolume:(float)volume {
    _ambientVolume = MAX(0, MIN(1, volume));
    [self changed];
}

- (void)setMusicVolume:(float)volume {
    _musicVolume = MAX(0, MIN(1, volume));
    [self changed];
}

- (void)setSpatial:(BOOL)spatial {
    _spatial = spatial;
    [self changed];
}

- (void)bringForward:(NSInteger)index {
    _front = index;
    [self changed];
}

- (void)startIfNeeded {
    if (!SGEnabled(SGKeyAmbient) || !_playing) return;
    _started = YES;
    [[SGAmbientEngine shared] play];
    [[SGAmbientScene shared] setPlaying:YES];
    [self apply];
}

- (void)play {
    if (!SGEnabled(SGKeyAmbient)) return;
    _playing = YES;
    [self startIfNeeded];
    [self changed];
}

- (void)pause {
    _playing = NO;
    if (!SGPlayerState().isPlaying) MPNowPlayingInfoCenter.defaultCenter.nowPlayingInfo = nil;
    [[SGAmbientEngine shared] pauseWithFade:0.4];
    [[SGAmbientScene shared] setPlaying:NO];
    [self changed];
}

- (void)togglePlaying { _playing ? [self pause] : [self play]; }

#pragma mark timer

- (void)cycleTimer {
    NSInteger current = 0;
    if (_timerEnd) {
        NSInteger minutes = (NSInteger)ceil([_timerEnd timeIntervalSinceNow] / 60.0);
        NSInteger best = 0;
        for (NSInteger i = 0; i < kTimerChoiceCount; i++) if (labs(kTimerChoices[i] - minutes) < labs(kTimerChoices[best] - minutes)) best = i;
        current = best;
    }
    [self setTimerMinutes:kTimerChoices[(current + 1) % kTimerChoiceCount]];
}

- (void)setTimerMinutes:(NSInteger)minutes {
    [_timer invalidate]; _timer = nil;
    [_fadeTimer invalidate]; _fadeTimer = nil;
    _timerFading = NO;
    if (minutes <= 0) {
        _timerEnd = nil;
        [self changed];
        return;
    }
    _timerEnd = [NSDate dateWithTimeIntervalSinceNow:minutes * 60];
    _timer = [NSTimer scheduledTimerWithTimeInterval:1 target:self selector:@selector(timerTick) userInfo:nil repeats:YES];
    static const NSInteger fades[] = {10, 30, 60, 300};
    NSInteger choice = MIN(3, MAX(0, SGInt(SGKeyAmbientTimerFade, 0)));
    [self timerFades:fades[choice]];
    [self changed];
}

- (void)timerTick {
    if (!_timerEnd) return;
    if ([_timerEnd timeIntervalSinceNow] > 0) return;
    [self timerEnded];
}

- (void)timerFades:(NSTimeInterval)seconds {
    [_fadeTimer invalidate]; _fadeTimer = nil;
    if (!_timerEnd || seconds <= 0) return;
    NSDate *fadeAt = [_timerEnd dateByAddingTimeInterval:-seconds];
    NSTimeInterval wait = [fadeAt timeIntervalSinceNow];
    if (wait <= 0) { _timerFading = YES; return; }
    _fadeTimer = [NSTimer scheduledTimerWithTimeInterval:wait target:self selector:@selector(timerFadeDue) userInfo:nil repeats:NO];
}

- (void)timerFadeDue {
    _timerFading = YES;
    [[SGAmbientEngine shared] setMaster:0 ramp:MAX(1, [_timerEnd timeIntervalSinceNow])];
}

- (void)timerEnded {
    [_timer invalidate]; _timer = nil;
    [_fadeTimer invalidate]; _fadeTimer = nil;
    _timerEnd = nil;
    _timerFading = NO;
    [self pause];
}

#pragma mark player and remote

- (void)playerStateDidChange:(SPTPlayerState *)state {
    [[SGAmbientEngine shared] listen:SGFlag(SGKeyAmbientDuck, NO) || SGFlag(SGKeyAmbientPodcastPause, NO)];
    BOOL playing = state.isPlaying;
    if (_musicWasPlaying != playing) {
        _musicWasPlaying = playing;
        if (playing && _playing) {
            BOOL podcast = [SGURIString(state.track.URI) containsString:@":episode:"];
            if (podcast && SGFlag(SGKeyAmbientPodcastPause, NO)) [[SGAmbientEngine shared] setMaster:0 ramp:0.5];
            else if (SGFlag(SGKeyAmbientDuck, NO)) [[SGAmbientEngine shared] setMaster:_ambientVolume ramp:1];
        } else if (!playing && _playing) {
            [[SGAmbientEngine shared] setMaster:_ambientVolume * kLevelScale[MIN(2, MAX(0, _level))] ramp:1];
        }
    }
    [self updateNowPlaying];
}

- (void)commands {
    MPRemoteCommandCenter *center = MPRemoteCommandCenter.sharedCommandCenter;
    __weak typeof(self) weak = self;
    [center.playCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        return [weak remote:0] ? MPRemoteCommandHandlerStatusSuccess : MPRemoteCommandHandlerStatusCommandFailed;
    }];
    [center.pauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        return [weak remote:1] ? MPRemoteCommandHandlerStatusSuccess : MPRemoteCommandHandlerStatusCommandFailed;
    }];
    [center.togglePlayPauseCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        return [weak remote:2] ? MPRemoteCommandHandlerStatusSuccess : MPRemoteCommandHandlerStatusCommandFailed;
    }];
    [center.nextTrackCommand addTargetWithHandler:^MPRemoteCommandHandlerStatus(MPRemoteCommandEvent *event) {
        return [weak remote:3] ? MPRemoteCommandHandlerStatusSuccess : MPRemoteCommandHandlerStatusCommandFailed;
    }];
}

- (BOOL)remote:(NSInteger)command {
    if (SGPlayerState().isPlaying) return NO;
    switch (command) {
        case 0: [self play]; return YES;
        case 1: [self pause]; return YES;
        case 2: [self togglePlaying]; return YES;
        case 3: [self stepScene:1]; return YES;
    }
    return NO;
}

- (void)updateNowPlaying {
    MPNowPlayingInfoCenter *center = MPNowPlayingInfoCenter.defaultCenter;
    if (!_playing || SGPlayerState().isPlaying) return;
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = [self title];
    info[MPMediaItemPropertyArtist] = @"Ambient";
    info[MPNowPlayingInfoPropertyPlaybackRate] = @1;
    UIImage *artwork = _artwork;
    if (artwork) info[MPMediaItemPropertyArtwork] = [[MPMediaItemArtwork alloc] initWithBoundsSize:artwork.size requestHandler:^UIImage *(CGSize size) { return artwork; }];
    center.nowPlayingInfo = info;
}

#pragma mark notifications

- (void)libraryChanged {
    [self settleScene];
    [self changed];
}

- (void)engineChanged {
    if (_playing) [self apply];
}

- (void)defaultsChanged {
    if (_commanding) return;
    [self restore];
    [self changed];
}

- (void)dealloc {
    [_timer invalidate];
    [_fadeTimer invalidate];
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

@end
