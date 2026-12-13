// The files behind a sound: where one lives, how it is read, and the audio stream the engine schedules.
//
// A file is named by the catalog (name, size, frames, SHA-256) and sits on the phone under the library's
// directory. It is stored ciphered: SGAmbientCipherFile reads it with a key and an IV the catalog hands
// over (AES-CTR; a file with no key is plain), SGAmbientReader is the read the audio system calls, and
// SGAmbientStream turns that into PCM through AudioFile's callbacks and ExtAudioFile, so nothing is
// ever written out deciphered. A decoded chunk the engine keeps to replay is an SGAmbientClip.
//
// Threading: the stream reads on the engine's stream queue; the file and its reader are not shared
// between two streams.
#import <Foundation/Foundation.h>
#import <AVFoundation/AVFoundation.h>

@interface SGAmbientFile : NSObject
@property (nonatomic, copy) NSString *name;      // the catalog's name for it, its key
@property (nonatomic, copy) NSString *sha256;
@property (nonatomic, copy) NSString *devPath;   // where it is on this phone, once downloaded
@property (nonatomic) unsigned long long size;
@property (nonatomic) unsigned long long frames;
@property (nonatomic) BOOL plus;
@property (nonatomic, readonly) BOOL unlocked;   // this build has no paywall: every file is
@property (nonatomic, readonly) BOOL downloaded; // on the phone and the right size
@end

// A ciphered file open for reading. `key` and `iv` are 16 bytes each; no key reads it plain.
// The library holds the catalog's keys: these answer them for a file by name.
NSData *SGAmbientKeyForFile(NSString *name);
NSData *SGAmbientIVForFile(NSString *name);
@interface SGAmbientCipherFile : NSObject
@property (nonatomic, readonly) unsigned long long size;
+ (instancetype)openPath:(NSString *)path key:(NSData *)key iv:(NSData *)iv;
- (unsigned long long)readAt:(unsigned long long)offset length:(unsigned long long)length into:(void *)buffer;
@end

// The audio system's read: an SGAmbientCipherFile behind AudioFileOpenWithCallbacks.
@interface SGAmbientReader : NSObject
@property (nonatomic, readonly) unsigned long long size;
- (instancetype)initWithFile:(SGAmbientCipherFile *)file;
- (unsigned long long)readAt:(unsigned long long)offset length:(unsigned long long)length into:(void *)buffer;
@end

// One sound's bed, open and decoded: stereo float PCM at the file's own rate.
@interface SGAmbientStream : NSObject
@property (nonatomic, readonly) double seconds;
@property (nonatomic, readonly) BOOL exact;     // the file's frames are known, so the loop is exact
@property (nonatomic, readonly) unsigned int decoded;
// nil when it opens; `why` receives the reason when it does not.
+ (instancetype)streamOf:(SGAmbientFile *)file frames:(unsigned long long)frames why:(NSString **)why;
- (BOOL)open:(NSString **)why;
- (unsigned int)read:(unsigned int)frames left:(float *)left right:(float *)right;
- (BOOL)skip:(unsigned int)frames;
- (BOOL)rewindTo:(unsigned int)frame why:(NSString **)why;
- (BOOL)bakeHead;   // keeps the first frames, for the seam of a loop
- (AVAudioPCMBuffer *)nextChunk:(unsigned int)frames;
- (void)stop;
- (void)closeFile;
- (void)close;
@end

// A decoded chunk, held for replay: its buffer, how much of it was used and what it costs in bytes.
@interface SGAmbientClip : NSObject
@property (nonatomic, strong) AVAudioPCMBuffer *buffer;
@property (nonatomic) unsigned long long used;
@property (nonatomic) unsigned long long bytes;
@end
