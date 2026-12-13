// Listens through the microphone, keeps the audio in chunks, measures what is heard (level, six
// bands, a beat) for the orb, and asks Shazam for a signature every few seconds. It also owns the
// recording of the try and the waveform matcher the sync follows.
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

@class SGSongMatch, SGSongRecorder, SGWaveSync;

typedef NS_ENUM(NSInteger, SGSongListenerEnd) {
    SGSongListenerEndMatched = 0,
    SGSongListenerEndNoMatch = 1,
    SGSongListenerEndProblem = 2,
};

typedef struct {
    double start;     // seconds into the recording
    double seconds;   // how much audio the signature covers
} SGShazamWindow;

@interface SGSongListener : NSObject
@property (nonatomic, copy) void (^onLevel)(float level, NSArray<NSNumber *> *bands, float beat);
@property (nonatomic, copy) void (^onAsking)(BOOL asking);
@property (nonatomic, copy) void (^onMatch)(SGSongMatch *match);
@property (nonatomic, copy) void (^onEnd)(SGSongListenerEnd end, NSString *problem);
@property (nonatomic, readonly) double elapsed;
@property (nonatomic, readonly) BOOL pausedSpotify;
@property (nonatomic) BOOL keepsListening;
@property (nonatomic, readonly) SGWaveSync *waveSync;
// The try's recording; the controller makes it for the find it is saving.
@property (nonatomic, strong) SGSongRecorder *recorder;

- (void)start;
- (void)pause;
- (BOOL)resume;
- (void)stop;
- (void)finish:(SGSongListenerEnd)end;
// Asks Shazam now for the window, if a signature can be made from it.
- (void)ask:(SGShazamWindow)window;
@end
