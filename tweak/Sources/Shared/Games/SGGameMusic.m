// The clip a game plays, over the track's preview. See SGGameMusic.h.
#import "Shared/Games/SGGameMusic.h"
#import <AudioToolbox/AudioToolbox.h>

@interface SGGameMusic ()
@property (nonatomic, readwrite) BOOL dry;
@property (nonatomic, readwrite) BOOL gone;
@property (nonatomic, readwrite) NSInteger goneWhy;
@end

@implementation SGGameMusic {
    NSString *_context;
    AVAudioPlayer *_player;
    NSTimer *_timer;
    NSInteger _from, _until;
    double _length;
    BOOL _loading;
}

- (instancetype)initWithContext:(NSString *)context {
    if (!(self = [super init])) return nil;
    _context = [context copy];
    return self;
}

- (void)dealloc {
    [_timer invalidate];
    [_player stop];
}

- (void)begin {
    self.dry = NO;
}

- (void)askSingOn {
    // Sing is the player's, not the games': nothing to ask for here.
}

- (BOOL)playClip:(SGGameClip *)clip from:(NSInteger)from until:(NSInteger)until voice:(BOOL)voice {
    [self stopClip];
    _from = from;
    _until = until > from ? until : from;
    _length = MAX(1.0, (_until - _from) / 1000.0);
    if (!clip.previewURL) {
        self.dry = YES;
        [self reportQuiet:1];
        return NO;
    }
    self.dry = NO;
    _loading = YES;
    if (self.waiting) self.waiting();
    [[NSURLSession.sharedSession dataTaskWithURL:clip.previewURL completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!self->_loading) return;
            self->_loading = NO;
            NSError *problem = nil;
            AVAudioPlayer *player = data.length ? [[AVAudioPlayer alloc] initWithData:data error:&problem] : nil;
            if (!player) {
                self.dry = YES;
                [self reportQuiet:2];
                return;
            }
            self->_player = player;
            player.currentTime = 0;
            [player play];
            if (self.started) self.started();
            self->_timer = [NSTimer scheduledTimerWithTimeInterval:1.0 / 30.0 target:self selector:@selector(tick:) userInfo:nil repeats:YES];
        });
    }] resume];
    return YES;
}

- (void)tick:(NSTimer *)timer {
    if (!_player) return;
    double now = _player.currentTime;
    if (self.tick) self.tick(now);
    if (now >= _length || !_player.playing) {
        [self stopClip];
        if (self.ended) self.ended();
    }
}

- (void)attempt {
    // A retry is the pane asking for the same clip again.
}

- (void)jump {
    if (_player) _player.currentTime = 0;
}

- (void)pause {
    [_player pause];
}

- (void)end {
    [self stopClip];
    if (self.ended) self.ended();
}

- (void)stopClip {
    _loading = NO;
    [_timer invalidate];
    _timer = nil;
    [_player stop];
    _player = nil;
}

- (void)hold {
    [self pause];
}

- (void)sound:(NSInteger)sound {
    AudioServicesPlaySystemSound((SystemSoundID)sound);
}

- (void)quiet:(NSInteger)why {
    [self reportQuiet:why];
}

- (void)reportQuiet:(NSInteger)why {
    self.gone = YES;
    self.goneWhy = why;
    if (self.quiet) self.quiet(why);
}

@end
