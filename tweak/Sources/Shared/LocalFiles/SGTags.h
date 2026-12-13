// Tags of a local file: ID3v2 (MP3) and the MP4 atoms (M4A, ALAC) that carry the same fields, and the
// artwork inside them. The file's own bytes are the source of truth: a tag is read into an
// SGLocalTags, and writing one rebuilds the tag in place and copies the audio after it.
//
// Chroma's own parsers are private and were read only through their class dumps
// (SGID3Tag/SGID3Frame/SGMP4Atom in 01-core-dylib-members.md), so the parsing and writing below follow
// the published ID3v2.3/2.4 and ISO-BMFF (MP4) formats. What Chroma's code decides that a format does
// not - which fields it shows, what it refuses to write - is taken from its strings
// (01-core-dylib-strings.md) and marked where it matters.
#import <Foundation/Foundation.h>

// A four character code as a string, with the MP4 copyright sign kept ("©nam"): the bytes are read
// as Latin-1 so 0xA9 survives.
NSString *SGFourCC(uint32_t code);
uint32_t SGFourCCValue(NSString *text);

#pragma mark - ID3v2

// One frame of an ID3v2 tag: its identifier ("TIT2", "APIC"), its two flag bytes and its payload.
@interface SGID3Frame : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic) uint16_t flags;
@property (nonatomic, strong) NSData *raw;
@end

// A parsed ID3v2 tag at the head of a file. `audioStart` is where the audio begins, past the tag and
// its footer; `problem` is the reason the tag cannot be edited, or nil.
@interface SGID3Tag : NSObject
@property (nonatomic) BOOL present;
@property (nonatomic) int major;
@property (nonatomic) unsigned long long audioStart;
@property (nonatomic, strong) NSMutableArray<SGID3Frame *> *frames;
@property (nonatomic, copy) NSString *problem;

+ (instancetype)tagWithData:(NSData *)data;
- (SGID3Frame *)frameWithIdentifier:(NSString *)identifier;
// The text of a frame, decoded for its encoding byte; nil when the frame is absent or empty.
- (NSString *)textForIdentifier:(NSString *)identifier;
// The front cover in APIC (v2.3/2.4) or PIC (v2.2), else the first picture there is.
- (NSData *)artwork;
@end

#pragma mark - MP4

// One ISO-BMFF atom. A container keeps its children parsed and its `prefix` (the version/flags word
// `meta` carries before its children); a leaf keeps its payload.
@interface SGMP4Atom : NSObject
@property (nonatomic) uint32_t type;
@property (nonatomic, strong) NSData *payload;
@property (nonatomic, strong) NSMutableArray<SGMP4Atom *> *children;
@property (nonatomic, strong) NSData *prefix;

+ (instancetype)atomWithType:(uint32_t)type;
// The atoms in a file or buffer, for anything that wants to walk a container by hand.
+ (NSArray<SGMP4Atom *> *)atomsWithData:(NSData *)data;
- (SGMP4Atom *)childOfType:(uint32_t)type;
// The child following `types` from here, e.g. moov → udta → meta → ilst.
- (SGMP4Atom *)descendantOfTypes:(NSArray<NSNumber *> *)types;
// The value of a metadata `data` atom (the 8 byte type/locale header skipped), or the whole payload.
- (NSData *)dataValue;
@end

#pragma mark - Files

// Everything the mod reads out of a file's tags, and what it can write back. The fields are Chroma's
// (SGLocalTags in 01-core-dylib-members.md); `readOnlyReason` is one of its own strings when the file
// cannot be edited here.
@interface SGLocalTags : NSObject
@property (nonatomic) BOOL extended;          // the tag had an extended header or more than one stream
@property (nonatomic) BOOL hasCover;
@property (nonatomic) BOOL writable;
@property (nonatomic) BOOL ratedExplicit;      // the explicit flag was found in the tag
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, copy) NSString *albumArtist;
@property (nonatomic, copy) NSString *genre;
@property (nonatomic) NSInteger year;
@property (nonatomic) NSInteger trackNumber;
@property (nonatomic) NSInteger trackCount;
@property (nonatomic) NSInteger discNumber;
@property (nonatomic) double bitRate;          // bits per second
@property (nonatomic, strong) NSData *cover;
@property (nonatomic) double duration;         // seconds
@property (nonatomic, copy) NSString *readOnlyReason;
@property (nonatomic, copy) NSString *format;  // "MP3", "M4A", ...
@property (nonatomic, copy) NSString *lyrics;

// Reads the tags of `file`; never nil, an unreadable file answers with a readOnlyReason.
+ (instancetype)tagsForFile:(NSURL *)file;
// Writes these tags back into `file`, with `cover` replacing the artwork (nil leaves it as it is, and
// an empty cover removes it). Returns nil on success, else the reason it could not be written.
- (NSString *)writeToFile:(NSURL *)file cover:(NSData *)cover;
@end
