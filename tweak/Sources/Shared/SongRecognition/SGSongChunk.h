// A piece of microphone audio, and when it was heard on the recording's clock.
#import <AVFoundation/AVFoundation.h>

@interface SGSongChunk : NSObject
@property (nonatomic, strong) AVAudioPCMBuffer *buffer;
@property (nonatomic) double time;
@end
