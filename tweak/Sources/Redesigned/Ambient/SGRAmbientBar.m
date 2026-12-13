#import "Redesigned/Ambient/SGRAmbientBar.h"
#import "Shared/Ambient/SGAmbient.h"
#import "Shared/Ambient/SGAmbientScene.h"
#import "Redesigned/Kit/SGRKit.h"

NSNotificationName const SGRAmbientPlayerDidChangeNotification = @"spotifyglass.redesign.ambient.playerDidChange";

@implementation SGRAmbientBarOverlay {
    SGAmbientSceneView *_art;
    UIButton *_play;
    UIButton *_next;
    CGRect _artwork;
    id _logNone;
    NSInteger _logRatio;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [SGRPrimary() colorWithAlphaComponent:0.08];
    _art = [[SGAmbientSceneView alloc] initWithRole:2];
    [self addSubview:_art];
    _play = [self button:@"play.fill" action:@selector(togglePlay)];
    _next = [self button:@"forward.fill" action:@selector(nextScene)];
    [self addSubview:_play];
    [self addSubview:_next];
    [self addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(open)]];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:SGAmbientDidChangeNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(refresh) name:SGRAmbientPlayerDidChangeNotification object:nil];
    [self refresh];
    return self;
}

- (UIButton *)button:(NSString *)symbol action:(SEL)action {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
    [button setImage:[UIImage systemImageNamed:symbol] forState:UIControlStateNormal];
    button.tintColor = SGRPrimary();
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return button;
}

- (void)refresh {
    SGAmbient *ambient = [SGAmbient shared];
    BOOL active = ambient.playing;
    self.hidden = !active;
    [_play setImage:[UIImage systemImageNamed:ambient.playing ? @"pause.fill" : @"play.fill"] forState:UIControlStateNormal];
    _art.alpha = active ? 1 : 0;
    [self setNeedsLayout];
}

- (void)placeArtwork:(CGRect)artwork radius:(CGFloat)radius {
    _artwork = artwork;
    _art.layer.cornerRadius = radius;
    _art.clipsToBounds = radius > 0;
    [self setNeedsLayout];
}

- (void)togglePlay { [[SGAmbient shared] togglePlaying]; }
- (void)nextScene { [[SGAmbient shared] stepScene:1]; }

- (void)open {
    [NSNotificationCenter.defaultCenter postNotificationName:SGAmbientOpenNotification object:@(SGAmbientHostBar)];
}

- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }

- (void)layoutSubviews {
    [super layoutSubviews];
    self.layer.cornerRadius = self.bounds.size.height / 2;
    _art.frame = _artwork;
    CGFloat height = self.bounds.size.height;
    _next.frame = CGRectMake(self.bounds.size.width - 40, (height - 32) / 2, 32, 32);
    _play.frame = CGRectMake(self.bounds.size.width - 76, (height - 32) / 2, 32, 32);
}

@end

@implementation SGRAmbientBarWatcher
- (void)playerStateDidChange:(SPTPlayerState *)state {
    [NSNotificationCenter.defaultCenter postNotificationName:SGRAmbientPlayerDidChangeNotification object:nil];
}
@end

@implementation SGRAmbientPlayerWatcher
- (void)playerStateDidChange:(SPTPlayerState *)state {
    [NSNotificationCenter.defaultCenter postNotificationName:SGRAmbientPlayerDidChangeNotification object:nil];
}
@end

void SGRAmbientStartWatching(void) {
    static SGRAmbientBarWatcher *bar;
    static SGRAmbientPlayerWatcher *player;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        bar = [SGRAmbientBarWatcher new];
        player = [SGRAmbientPlayerWatcher new];
        SGAddPlayerStateObserver(bar);
        SGAddPlayerStateObserver(player);
    });
}
