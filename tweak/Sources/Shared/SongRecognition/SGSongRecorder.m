#import <Accelerate/Accelerate.h>
#import "Core/SGCore.h"
#import "SGSongFind.h"
#import "SGSongRecorder.h"
#import "SongRecognition.h"

@implementation SGSongRecorder {
    SGSongFind *_find;
    dispatch_queue_t _queue;
    AVAudioFile *_file;
    NSURL *_url;
    NSMutableArray<NSNumber *> *_peaks;
    double _seconds;
    BOOL _closed;
}

- (instancetype)initForFind:(SGSongFind *)find {
    self = [super init];
    if (!self) return nil;
    _find = find;
    _queue = dispatch_queue_create("spotifyglass.song-recorder", DISPATCH_QUEUE_SERIAL);
    _peaks = [NSMutableArray array];
    _url = find.audioURL;
    [NSFileManager.defaultManager createDirectoryAtURL:SGSongRecognitionDirectory()
                          withIntermediateDirectories:YES attributes:nil error:nil];
    [NSFileManager.defaultManager removeItemAtURL:_url error:nil];
    return self;
}

- (void)append:(AVAudioPCMBuffer *)buffer {
    if (!buffer || buffer.frameLength == 0) return;
    AVAudioPCMBuffer *copy = buffer;
    dispatch_async(_queue, ^{
        if (self->_closed) return;
        NSError *error = nil;
        if (!self->_file) {
            self->_file = [[AVAudioFile alloc] initForWriting:self->_url settings:copy.format.settings error:&error];
            if (!self->_file) {
                SGLog(@"song recording could not be opened: %@", error.localizedDescription);
                return;
            }
        }
        if (![self->_file writeFromBuffer:copy error:&error]) {
            SGLog(@"song recording could not be written: %@", error.localizedDescription);
            return;
        }
        float peak = 0;
        if (copy.floatChannelData) {
            vDSP_maxmgv(copy.floatChannelData[0], 1, &peak, copy.frameLength);
            [self->_peaks addObject:@(MIN(1, peak))];
        }
        self->_seconds += copy.frameLength / copy.format.sampleRate;
    });
}

- (NSArray<NSNumber *> *)levels {
    return _peaks;
}

- (void)finish:(void (^)(SGSongFind *))done {
    dispatch_async(_queue, ^{
        [self closeFile];
        self->_find.seconds = self->_seconds;
        self->_find.levels = self->_peaks;
        if (!SGSongRecognitionSavesRecordings()) [NSFileManager.defaultManager removeItemAtURL:self->_url error:nil];
        SGSongFind *find = self->_find;
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(find); });
    });
}

- (void)cancel {
    dispatch_async(_queue, ^{
        [self closeFile];
        [NSFileManager.defaultManager removeItemAtURL:self->_url error:nil];
    });
}

- (void)closeFile {
    if (_closed) return;
    _closed = YES;
    _file = nil;   // dealloc closes the file and flushes it
}

@end
