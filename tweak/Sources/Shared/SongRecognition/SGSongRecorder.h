// Writes the microphone audio of one try beside its find, and keeps the peaks the history row draws
// as a waveform. Only the saved recordings stay on the iPhone (the Save Recordings setting); a find
// keeps its card either way.
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

@class SGSongFind;

@interface SGSongRecorder : NSObject
- (instancetype)initForFind:(SGSongFind *)find;
// Called from the microphone's queue with every buffer the listener takes.
- (void)append:(AVAudioPCMBuffer *)buffer;
// 0...1 peaks, one per buffer written.
- (NSArray<NSNumber *> *)levels;
// Closes the file and hands the finished find back on the main queue.
- (void)finish:(void (^)(SGSongFind *find))done;
- (void)cancel;
@end
