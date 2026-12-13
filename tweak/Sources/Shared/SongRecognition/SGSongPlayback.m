#import "Core/SGCore.h"
#import "SGSongFind.h"
#import "SGSongPlayback.h"

@interface SGSongPlayback () <AVAudioPlayerDelegate>
@end

@implementation SGSongPlayback {
    AVAudioPlayer *_player;
    SGSongFind *_find;
    void (^_onChange)(void);
}

- (BOOL)playing { return _player.isPlaying; }
- (double)time { return _player.currentTime; }
- (SGSongFind *)find { return _find; }
- (void (^)(void))onChange { return _onChange; }
- (void)setOnChange:(void (^)(void))onChange { _onChange = onChange; }

- (BOOL)toggle:(SGSongFind *)find {
    if (_find == find && _player.isPlaying) {
        [self stop];
        return NO;
    }
    [self stop];
    NSURL *url = find.audioURL;
    if (!url || ![NSFileManager.defaultManager fileExistsAtPath:url.path]) {
        SGLog(@"song playback: no recording for %@", find.title);
        return NO;
    }
    NSError *error = nil;
    _player = [[AVAudioPlayer alloc] initWithContentsOfURL:url error:&error];
    if (!_player) {
        SGLog(@"song playback: %@", error.localizedDescription);
        return NO;
    }
    _find = find;
    _player.delegate = self;
    [_player play];
    if (_onChange) _onChange();
    return YES;
}

- (void)stop {
    [_player stop];
    _player = nil;
    _find = nil;
    if (_onChange) _onChange();
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)successfully {
    _player = nil;
    _find = nil;
    if (_onChange) _onChange();
}

@end
