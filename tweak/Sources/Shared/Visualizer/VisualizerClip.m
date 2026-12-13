#import "VisualizerClip.h"
#import <CoreVideo/CoreVideo.h>
#import "Core/SGCore.h"

@implementation SGVisualizerClip {
    AVPlayer *_player;
    AVPlayerItemVideoOutput *_output;
    CVMetalTextureCacheRef _cache;
    CVMetalTextureRef _metal;
    id<MTLTexture> _frame;
    id _endObserver;
    BOOL _playing;
    NSURL *_file;
    id<MTLDevice> _device;
}

- (instancetype)initWithFile:(NSURL *)file device:(id<MTLDevice>)device {
    if (!(self = [super init])) return nil;
    _file = [file copy];
    _device = device;
    if (_device) CVMetalTextureCacheCreate(NULL, NULL, _device, NULL, &_cache);
    _player = [AVPlayer playerWithURL:file];
    _player.actionAtItemEnd = AVPlayerActionAtItemEndPause;
    _player.muted = YES;
    _output = [[AVPlayerItemVideoOutput alloc] initWithPixelBufferAttributes:@{
        (id)kCVPixelBufferPixelFormatTypeKey: @(kCVPixelFormatType_32BGRA),
        (id)kCVPixelBufferMetalCompatibilityKey: @YES,
    }];
    return self;
}

- (void)dealloc {
    if (_endObserver) [NSNotificationCenter.defaultCenter removeObserver:_endObserver];
    [_player pause];
    _frame = nil;
    if (_metal) CFRelease(_metal);
    _metal = NULL;
    if (_cache) CVMetalTextureCacheFlush(_cache, 0);
    if (_cache) CFRelease(_cache);
    _cache = NULL;
}

- (NSURL *)file { return _file; }
- (BOOL)playing { return _playing; }

- (void)setPlaying:(BOOL)playing {
    _playing = playing;
    if (playing) [_player play]; else [_player pause];
}

- (void)playAsset:(AVAsset *)asset size:(CGSize)size {
    AVPlayerItem *item = asset ? [AVPlayerItem playerItemWithAsset:asset] : [AVPlayerItem playerItemWithURL:_file];
    if (!item) return;
    if (_endObserver) [NSNotificationCenter.defaultCenter removeObserver:_endObserver];
    __weak typeof(self) weak = self;
    _endObserver = [NSNotificationCenter.defaultCenter addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
        object:item queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
        SGVisualizerClip *strong = weak;
        strong->_playing = NO;
        [strong->_player seekToTime:kCMTimeZero];
    }];
    [_player replaceCurrentItemWithPlayerItem:item];
    [item addOutput:_output];
    if (_playing) [_player play];
}

- (id<MTLTexture>)frameKeeping:(id __autoreleasing *)owner {
    if (!_cache || !_player.currentItem) return _frame;
    CMTime time = _player.currentItem.currentTime;
    if (![_output hasNewPixelBufferForItemTime:time]) return _frame;
    CVPixelBufferRef buffer = [_output copyPixelBufferForItemTime:time itemTimeForDisplay:NULL];
    if (!buffer) return _frame;
    size_t width = CVPixelBufferGetWidth(buffer), height = CVPixelBufferGetHeight(buffer);
    CVMetalTextureRef metal = NULL;
    CVReturn result = CVMetalTextureCacheCreateTextureFromImage(NULL, _cache, buffer, NULL,
        MTLPixelFormatBGRA8Unorm, width, height, 0, &metal);
    CVPixelBufferRelease(buffer);
    if (result != kCVReturnSuccess || !metal) return _frame;
    if (_metal) CFRelease(_metal);
    _metal = metal;
    _frame = CVMetalTextureGetTexture(metal);
    if (owner) *owner = _frame;
    return _frame;
}
@end
