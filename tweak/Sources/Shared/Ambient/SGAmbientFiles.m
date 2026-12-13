#import "Shared/Ambient/SGAmbientFiles.h"
#import <AudioToolbox/AudioToolbox.h>
#import <CommonCrypto/CommonCryptor.h>
#import <fcntl.h>
#import <unistd.h>
#import <sys/stat.h>

#pragma mark - the file

@implementation SGAmbientFile

// spour is not sold in parts, so nothing here is held back. The flag is kept because the catalog
// carries it and the rows read it.
- (BOOL)unlocked { return YES; }

- (BOOL)downloaded {
    if (!_devPath.length) return NO;
    NSDictionary *attributes = [NSFileManager.defaultManager attributesOfItemAtPath:_devPath error:nil];
    if (!attributes) return NO;
    return !_size || [attributes[NSFileSize] unsignedLongLongValue] >= _size;
}

@end

#pragma mark - the ciphered file

@implementation SGAmbientCipherFile {
    int _fd;
    unsigned char _key[16];
    unsigned char _iv[16];
    BOOL _plain;
    unsigned long long _size;
}

+ (instancetype)openPath:(NSString *)path key:(NSData *)key iv:(NSData *)iv {
    if (!path.length) return nil;
    int fd = open(path.fileSystemRepresentation, O_RDONLY);
    if (fd < 0) return nil;
    SGAmbientCipherFile *file = [self new];
    file->_fd = fd;
    struct stat info;
    file->_size = fstat(fd, &info) == 0 ? (unsigned long long)info.st_size : 0;
    file->_plain = key.length != 16 || iv.length != 16;
    if (!file->_plain) {
        [key getBytes:file->_key length:16];
        [iv getBytes:file->_iv length:16];
    }
    return file;
}

- (unsigned long long)size { return _size; }

// The counter block `block` past the IV, incremented as one 128-bit big-endian number: AES-CTR's.
static void counterBlock(const unsigned char *iv, unsigned long long block, unsigned char *out) {
    memcpy(out, iv, 16);
    unsigned long long carry = block;
    for (int i = 15; i >= 0 && carry; i--) {
        unsigned long long sum = out[i] + (carry & 0xff);
        out[i] = (unsigned char)(sum & 0xff);
        carry = (carry >> 8) + (sum >> 8);
    }
}

- (unsigned long long)readAt:(unsigned long long)offset length:(unsigned long long)length into:(void *)buffer {
    if (_fd < 0 || !buffer || !length || offset >= _size) return 0;
    if (length > _size - offset) length = _size - offset;
    ssize_t got = pread(_fd, buffer, (size_t)length, (off_t)offset);
    if (got <= 0) return 0;
    if (_plain) return (unsigned long long)got;

    unsigned char counter[16];
    counterBlock(_iv, offset / 16, counter);
    CCCryptorRef cryptor = NULL;
    CCCryptorStatus status = CCCryptorCreateWithMode(kCCDecrypt, kCCModeCTR, kCCAlgorithmAES, ccNoPadding,
        counter, _key, 16, NULL, 0, 0, kCCModeOptionCTR_BE, &cryptor);
    if (status != kCCSuccess || !cryptor) return 0;
    size_t skip = (size_t)(offset % 16), out = 0;
    if (skip) {
        unsigned char waste[16] = {0}, keystream[16];
        size_t moved = 0;
        CCCryptorUpdate(cryptor, waste, skip, keystream, sizeof keystream, &moved);
    }
    CCCryptorUpdate(cryptor, buffer, (size_t)got, buffer, (size_t)got, &out);
    CCCryptorRelease(cryptor);
    return out;
}

- (void)dealloc {
    if (_fd >= 0) close(_fd);
}

@end

#pragma mark - the reader

@implementation SGAmbientReader {
    SGAmbientCipherFile *_file;
}

- (instancetype)initWithFile:(SGAmbientCipherFile *)file {
    if (!(self = [super init])) return nil;
    _file = file;
    return self;
}

- (unsigned long long)size { return _file.size; }
- (unsigned long long)readAt:(unsigned long long)offset length:(unsigned long long)length into:(void *)buffer {
    return [_file readAt:offset length:length into:buffer];
}

@end

#pragma mark - the stream

static OSStatus streamRead(void *client, SInt64 position, UInt32 count, void *buffer, UInt32 *actual) {
    SGAmbientReader *reader = (__bridge SGAmbientReader *)client;
    unsigned long long got = [reader readAt:(unsigned long long)position length:count into:buffer];
    if (actual) *actual = (UInt32)got;
    return noErr;
}

static SInt64 streamSize(void *client) {
    return (SInt64)((SGAmbientReader *)(__bridge SGAmbientReader *)client).size;
}

@implementation SGAmbientStream {
    SGAmbientFile *_file;
    SGAmbientReader *_reader;
    AudioFileID _fileID;
    ExtAudioFileRef _extended;
    UInt32 _channels;
    AVAudioFormat *_format;     // the file's own
    AVAudioFormat *_stereo;     // what reads come out as
    AVAudioPCMBuffer *_head;
    UInt32 _seam;
    UInt32 _kept;
    UInt32 _position;
    SInt64 _fileFrames;
    BOOL _stopped;
    BOOL _exact;
    UInt32 _decoded;
    BOOL _open;
}

+ (instancetype)streamOf:(SGAmbientFile *)file frames:(unsigned long long)frames why:(NSString **)why {
    SGAmbientStream *stream = [self new];
    stream->_file = file;
    stream->_fileFrames = (SInt64)frames;
    if (![stream open:why]) return nil;
    return stream;
}

- (BOOL)open:(NSString **)why {
    if (_open) return YES;
    NSData *key = SGAmbientKeyForFile(_file.name);
    NSData *iv = SGAmbientIVForFile(_file.name);
    SGAmbientCipherFile *cipher = [SGAmbientCipherFile openPath:_file.devPath key:key iv:iv];
    if (!cipher) {
        if (why) *why = @"is not on the phone";
        return NO;
    }
    _reader = [[SGAmbientReader alloc] initWithFile:cipher];
    OSStatus status = AudioFileOpenWithCallbacks((__bridge void *)_reader, streamRead, NULL, streamSize,
        NULL, 0, &_fileID);
    if (status != noErr) {
        if (why) *why = @"cannot be read";
        return NO;
    }
    AudioStreamBasicDescription fileFormat = {0};
    UInt32 size = sizeof fileFormat;
    if (AudioFileGetProperty(_fileID, kAudioFilePropertyDataFormat, &size, &fileFormat) != noErr
        || ExtAudioFileWrapAudioFileID(_fileID, false, &_extended) != noErr) {
        if (why) *why = @"cannot be read";
        return NO;
    }
    _channels = 2;   // the client format is stereo whatever the file is
    AudioStreamBasicDescription client = {0};
    client.mSampleRate = fileFormat.mSampleRate > 0 ? fileFormat.mSampleRate : 44100;
    client.mFormatID = kAudioFormatLinearPCM;
    client.mFormatFlags = kAudioFormatFlagsNativeFloatPacked | kAudioFormatFlagIsNonInterleaved;
    client.mChannelsPerFrame = _channels;
    client.mBitsPerChannel = 32;
    client.mFramesPerPacket = 1;
    client.mBytesPerFrame = 4;
    client.mBytesPerPacket = 4;
    status = ExtAudioFileSetProperty(_extended, kExtAudioFileProperty_ClientDataFormat, sizeof client, &client);
    if (status != noErr) {
        if (why) *why = @"has a format this phone cannot read";
        return NO;
    }
    _format = [[AVAudioFormat alloc] initWithStreamDescription:&fileFormat];
    _stereo = [[AVAudioFormat alloc] initWithStreamDescription:&client];
    if (_fileFrames <= 0) {
        SInt64 frames = 0;
        size = sizeof frames;
        if (ExtAudioFileGetProperty(_extended, kExtAudioFileProperty_FileLengthFrames, &size, &frames) == noErr) {
            _fileFrames = frames;
        }
    }
    _exact = _fileFrames > 0;
    _seam = 1024;   // a short crossfade of the head at the loop
    _open = YES;
    return YES;
}

- (double)seconds {
    double rate = _format.sampleRate ?: 44100;
    return _fileFrames > 0 ? (double)_fileFrames / rate : 0;
}
- (BOOL)exact { return _exact; }
- (unsigned int)decoded { return _decoded; }

// One ExtAudioFile read into `frames` of stereo float, mono copied to both sides.
- (UInt32)readInto:(float *)left right:(float *)right frames:(UInt32)frames {
    if (!_open || !frames) return 0;
    UInt32 channels = _channels;
    AudioBufferList *list = (AudioBufferList *)malloc(sizeof(AudioBufferList) + (channels - 1) * sizeof(AudioBuffer));
    list->mNumberBuffers = channels;
    list->mBuffers[0].mNumberChannels = 1;
    list->mBuffers[0].mDataByteSize = frames * sizeof(float);
    list->mBuffers[0].mData = left;
    if (channels > 1) {
        list->mBuffers[1].mNumberChannels = 1;
        list->mBuffers[1].mDataByteSize = frames * sizeof(float);
        list->mBuffers[1].mData = right;
    }
    UInt32 wanted = frames;
    OSStatus status = ExtAudioFileRead(_extended, &wanted, list);
    free(list);
    if (status != noErr) return 0;
        _position += wanted;
    _decoded += wanted;
    return wanted;
}

- (unsigned int)read:(unsigned int)frames left:(float *)left right:(float *)right {
    return [self readInto:left right:right frames:frames];
}

- (BOOL)skip:(unsigned int)frames {
    if (!_open) return NO;
    SInt64 to = _position + frames;
    if (_fileFrames > 0 && to >= _fileFrames) to = _fileFrames ? (_fileFrames - 1) : 0;
    OSStatus status = ExtAudioFileSeek(_extended, to);
    if (status == noErr) _position = (UInt32)to;
    return status == noErr;
}

- (BOOL)rewindTo:(unsigned int)frame why:(NSString **)why {
    if (!_open) {
        if (why) *why = @"the file is closed";
        return NO;
    }
    OSStatus status = ExtAudioFileSeek(_extended, frame);
    if (status != noErr) {
        if (why) *why = @"seeking is not possible";
        return NO;
    }
    _position = frame;
    return YES;
}

- (BOOL)bakeHead {
    if (!_open || !_seam) return NO;
    AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:_stereo frameCapacity:_seam];
    if (!buffer) return NO;
    UInt32 got = [self readInto:buffer.floatChannelData[0] right:buffer.floatChannelData[1] frames:_seam];
    buffer.frameLength = got;
    _head = buffer;
    _kept = got;
    [self rewindTo:0 why:NULL];   // the head is the seam, not the start
    return got > 0;
}

- (AVAudioPCMBuffer *)nextChunk:(unsigned int)frames {
    if (!_open || !frames) return nil;
    AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:_stereo frameCapacity:frames];
    if (!buffer) return nil;
    UInt32 got = [self readInto:buffer.floatChannelData[0] right:buffer.floatChannelData[1] frames:frames];
    if (!got && _head) {
        // The end of a loop: the baked head plays once more, so the seam is a crossfade, not a gap.
        for (UInt32 i = 0; i < _head.frameLength; i++) {
            buffer.floatChannelData[0][i] = _head.floatChannelData[0][i];
            buffer.floatChannelData[1][i] = _head.floatChannelData[1][i];
        }
        got = _head.frameLength;
        [self rewindTo:_kept why:NULL];
    }
    buffer.frameLength = got;
    return got ? buffer : nil;
}

- (void)stop { _stopped = YES; }
- (void)closeFile {
    if (_extended) { ExtAudioFileDispose(_extended); _extended = NULL; }
    if (_fileID) { AudioFileClose(_fileID); _fileID = NULL; }
}
- (void)close {
    [self stop];
    [self closeFile];
    _open = NO;
}
- (void)dealloc { [self close]; }

@end

#pragma mark - a decoded clip

@implementation SGAmbientClip
@end
