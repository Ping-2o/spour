#import "SGTags.h"

// Tag reading and writing. The ID3v2 and MP4 layouts are the published ones (id3.org, ISO/IEC 14496-12);
// Chroma's own parsers are private, so where this file decides something a format leaves open it says so.

#pragma mark - bytes

static uint16_t SGBE16(const uint8_t *b) { return (uint16_t)((b[0] << 8) | b[1]); }
static uint32_t SGBE24(const uint8_t *b) { return ((uint32_t)b[0] << 16) | ((uint32_t)b[1] << 8) | b[2]; }
static uint32_t SGBE32(const uint8_t *b) {
    return ((uint32_t)b[0] << 24) | ((uint32_t)b[1] << 16) | ((uint32_t)b[2] << 8) | b[3];
}
static uint64_t SGBE64(const uint8_t *b) { return ((uint64_t)SGBE32(b) << 32) | SGBE32(b + 4); }
static uint32_t SGSyncsafe32(const uint8_t *b) {
    return ((uint32_t)(b[0] & 0x7f) << 21) | ((uint32_t)(b[1] & 0x7f) << 14) |
           ((uint32_t)(b[2] & 0x7f) << 7) | (b[3] & 0x7f);
}
static void SGAppendBE32(NSMutableData *data, uint32_t value) {
    uint8_t b[4] = { (uint8_t)(value >> 24), (uint8_t)(value >> 16), (uint8_t)(value >> 8), (uint8_t)value };
    [data appendBytes:b length:4];
}
static void SGAppendSyncsafe32(NSMutableData *data, uint32_t value) {
    uint8_t b[4] = { (uint8_t)((value >> 21) & 0x7f), (uint8_t)((value >> 14) & 0x7f),
                    (uint8_t)((value >> 7) & 0x7f), (uint8_t)(value & 0x7f) };
    [data appendBytes:b length:4];
}

NSString *SGFourCC(uint32_t code) {
    unichar c[4] = { (unichar)((code >> 24) & 0xff), (unichar)((code >> 16) & 0xff),
                     (unichar)((code >> 8) & 0xff), (unichar)(code & 0xff) };
    return [NSString stringWithCharacters:c length:4];
}

uint32_t SGFourCCValue(NSString *text) {
    uint32_t value = 0;
    for (NSUInteger i = 0; i < 4; i++) {
        unichar c = i < text.length ? [text characterAtIndex:i] : ' ';
        value = (value << 8) | (c & 0xff);
    }
    return value;
}

static NSString *SGLatin1(NSData *data) {
    if (!data.length) return nil;
    NSString *text = [[NSString alloc] initWithData:data encoding:NSISOLatin1StringEncoding];
    return text.length ? text : nil;
}

static NSData *SGTrimNulls(NSData *data) {
    const uint8_t *b = data.bytes;
    NSUInteger n = data.length;
    while (n && b[n - 1] == 0) n--;
    return [data subdataWithRange:NSMakeRange(0, n)];
}

#pragma mark - ID3v2

@implementation SGID3Frame
@end

// A frame identifier as v2.3/2.4 spell it: v2.2's three letter ids are mapped onto the same names so one
// reader serves both.
static NSString *SGID3Identifier(NSString *identifier, int major) {
    if (major != 2) return identifier;
    static NSDictionary *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map = @{ @"TT2": @"TIT2", @"TP1": @"TPE1", @"TP2": @"TPE2", @"TAL": @"TALB",
                 @"TCO": @"TCON", @"TYE": @"TYER", @"TRK": @"TRCK", @"TPA": @"TPOS",
                 @"TLE": @"TLEN", @"TCM": @"TCOM", @"TXT": @"TEXT", @"PIC": @"APIC",
                 @"ULT": @"USLT", @"TBP": @"TBPM", @"TCR": @"TCOP", @"TKE": @"TKEY" };
    });
    return map[identifier] ?: identifier;
}

static NSData *SGID3Unsynchronised(NSData *data) {
    const uint8_t *b = data.bytes;
    NSMutableData *out = [NSMutableData dataWithCapacity:data.length];
    for (NSUInteger i = 0; i < data.length; i++) {
        uint8_t byte = b[i];
        [out appendBytes:&byte length:1];
        if (byte == 0xff && i + 1 < data.length && b[i + 1] == 0x00) i++;
    }
    return out;
}

// The text of a frame body, decoded for the encoding byte ID3v2 puts first: 0 Latin-1, 1 UTF-16 with a
// BOM, 2 UTF-16 big-endian, 3 UTF-8. Multiple values (v2.4) are separated by a null; the first is kept.
static NSString *SGID3DecodeText(NSData *body) {
    if (!body.length) return nil;
    const uint8_t *b = body.bytes;
    uint8_t encoding = b[0];
    NSData *value = [body subdataWithRange:NSMakeRange(1, body.length - 1)];
    NSString *text = nil;
    switch (encoding) {
        case 0:
            text = SGLatin1(SGTrimNulls(value));
            break;
        case 1: {
            const uint8_t *v = value.bytes;
            if (value.length >= 2 && v[0] == 0xff && v[1] == 0xfe)
                text = [[NSString alloc] initWithData:[value subdataWithRange:NSMakeRange(2, value.length - 2)]
                                            encoding:NSUTF16LittleEndianStringEncoding];
            else if (value.length >= 2 && v[0] == 0xfe && v[1] == 0xff)
                text = [[NSString alloc] initWithData:[value subdataWithRange:NSMakeRange(2, value.length - 2)]
                                            encoding:NSUTF16BigEndianStringEncoding];
            else
                text = [[NSString alloc] initWithData:value encoding:NSUTF16LittleEndianStringEncoding];
            break;
        }
        case 2:
            text = [[NSString alloc] initWithData:value encoding:NSUTF16BigEndianStringEncoding];
            break;
        case 3:
            text = [[NSString alloc] initWithData:SGTrimNulls(value) encoding:NSUTF8StringEncoding];
            break;
        default:
            text = SGLatin1(SGTrimNulls(value));
            break;
    }
    NSRange nul = [text rangeOfString:@"\0"];
    if (nul.location != NSNotFound) text = [text substringToIndex:nul.location];
    text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return text.length ? text : nil;
}

// The picture in an APIC/PIC frame: encoding, mime (or a three letter format in v2.2), picture type, a
// description in the text encoding, then the image bytes.
static NSData *SGID3Picture(NSData *body, int major) {
    if (body.length < 5) return nil;
    const uint8_t *b = body.bytes;
    NSUInteger at = 1;
    if (major == 2) {
        at += 3;
    } else {
        while (at < body.length && b[at] != 0) at++;
        at++;
    }
    if (at >= body.length) return nil;
    at++;   // picture type
    // The description is in the text encoding, terminated by one null (Latin-1/UTF-8) or two (UTF-16).
    if (b[0] == 1 || b[0] == 2) {
        while (at + 1 < body.length && !(b[at] == 0 && b[at + 1] == 0)) at += 2;
        at += 2;
    } else {
        while (at < body.length && b[at] != 0) at++;
        at++;
    }
    if (at >= body.length) return nil;
    return [body subdataWithRange:NSMakeRange(at, body.length - at)];
}

@implementation SGID3Tag

+ (instancetype)tagWithData:(NSData *)data {
    SGID3Tag *tag = [SGID3Tag new];
    tag.frames = [NSMutableArray array];
    tag.present = NO;
    tag.audioStart = 0;
    if (data.length < 10) return tag;
    const uint8_t *b = data.bytes;
    if (memcmp(b, "ID3", 3) != 0) return tag;

    tag.present = YES;
    tag.major = b[3];
    uint8_t flags = b[5];
    uint32_t size = SGSyncsafe32(b + 6);
    unsigned long long total = 10ull + size;
    BOOL footer = tag.major == 4 && (flags & 0x10);
    if (footer) total += 10;
    // A size past the file is a damaged tag, not an audio start beyond the end: keep what is there.
    if (total > data.length) {
        tag.problem = @"The file's tag is damaged.";
        total = data.length;
    }
    tag.audioStart = total;
    if (tag.major < 2 || tag.major > 4) {
        tag.problem = [NSString stringWithFormat:@"The file's tags are in an unknown format (ID3v2.%d).", tag.major];
        return tag;
    }
    if (tag.major == 2) tag.problem = @"The file's tags are in the old ID3v2.2 format, which can't be edited here yet.";
    if (size > 64 * 1024 * 1024) tag.problem = @"The file's tags are too large.";

    NSUInteger end = MIN((NSUInteger)(10 + size), data.length);
    NSData *body = [data subdataWithRange:NSMakeRange(10, end - 10)];
    if (flags & 0x80) body = SGID3Unsynchronised(body);
    const uint8_t *f = body.bytes;
    NSUInteger at = 0;
    if (flags & 0x40) {
        if (tag.major == 3 && body.length >= 4)
            at = 4 + SGBE32(f);
        else if (tag.major == 4 && body.length >= 4)
            at = SGSyncsafe32(f);
        if (at > body.length) at = body.length;
    }
    NSUInteger header = tag.major == 2 ? 6 : 10;
    while (at + header <= body.length) {
        NSString *identifier;
        uint32_t length;
        uint16_t frameFlags = 0;
        if (tag.major == 2) {
            identifier = [[NSString alloc] initWithBytes:f + at length:3 encoding:NSISOLatin1StringEncoding];
            length = SGBE24(f + at + 3);
        } else {
            identifier = [[NSString alloc] initWithBytes:f + at length:4 encoding:NSISOLatin1StringEncoding];
            length = SGBE32(f + at + 4);
            frameFlags = SGBE16(f + at + 8);
            // v2.4 frame sizes are syncsafe; a plain size (the iTunes bug) is kept only when the
            // syncsafe reading overruns what is left.
            if (tag.major == 4) {
                uint32_t syncsafe = SGSyncsafe32(f + at + 4);
                if (syncsafe <= body.length - at - header) length = syncsafe;
            }
        }
        if (!identifier.length || [identifier hasPrefix:@"\0"] || [identifier characterAtIndex:0] == 0) break;
        if (at + header + length > body.length) {
            tag.problem = @"The file's tag is damaged.";
            break;
        }
        // Compressed or encrypted frames can't be read here; skipping them keeps the rest of the tag.
        BOOL skip = tag.major == 3 ? (frameFlags & 0x00c0) : (frameFlags & 0x000c);
        if (!skip) {
            SGID3Frame *frame = [SGID3Frame new];
            frame.identifier = SGID3Identifier(identifier, tag.major);
            frame.flags = frameFlags;
            NSData *raw = [body subdataWithRange:NSMakeRange(at + header, length)];
            if (tag.major == 4 && (frameFlags & 0x0002)) raw = SGID3Unsynchronised(raw);
            frame.raw = raw;
            [tag.frames addObject:frame];
        }
        at += header + length;
    }
    return tag;
}

- (SGID3Frame *)frameWithIdentifier:(NSString *)identifier {
    for (SGID3Frame *frame in self.frames)
        if ([frame.identifier isEqualToString:identifier]) return frame;
    return nil;
}

- (NSString *)textForIdentifier:(NSString *)identifier {
    SGID3Frame *frame = [self frameWithIdentifier:identifier];
    if (!frame) return nil;
    if ([identifier isEqualToString:@"USLT"] && frame.raw.length > 4) {
        // Lyrics: encoding, language (3 bytes), a description, then the words.
        const uint8_t *b = frame.raw.bytes;
        NSUInteger at = 4;
        if (b[0] == 1 || b[0] == 2) {
            while (at + 1 < frame.raw.length && !(b[at] == 0 && b[at + 1] == 0)) at += 2;
            at += 2;
        } else {
            while (at < frame.raw.length && b[at] != 0) at++;
            at++;
        }
        if (at < frame.raw.length) {
            NSMutableData *body = [NSMutableData dataWithBytes:b length:1];
            [body appendData:[frame.raw subdataWithRange:NSMakeRange(at, frame.raw.length - at)]];
            return SGID3DecodeText(body);
        }
    }
    return SGID3DecodeText(frame.raw);
}

- (NSData *)artwork {
    SGID3Frame *front = nil, *first = nil;
    for (SGID3Frame *frame in self.frames) {
        if (![frame.identifier isEqualToString:@"APIC"]) continue;
        if (!first) first = frame;
        if (self.major == 2) continue;   // PIC has a three letter format, not a mime string
        const uint8_t *b = frame.raw.bytes;
        // The picture type follows the mime string: find it the same way SGID3Picture does.
        NSUInteger at = 1;
        while (at < frame.raw.length && b[at] != 0) at++;
        at++;
        if (at < frame.raw.length && b[at] == 3) { front = frame; break; }
    }
    SGID3Frame *picked = front ?: first;
    return picked ? SGID3Picture(picked.raw, self.major) : nil;
}
@end

#pragma mark - MP4

static NSArray<SGMP4Atom *> *SGMP4Parse(NSData *data, NSUInteger location, NSUInteger end, BOOL insideIlst);

@implementation SGMP4Atom
+ (instancetype)atomWithType:(uint32_t)type {
    SGMP4Atom *atom = [SGMP4Atom new];
    atom.type = type;
    atom.children = [NSMutableArray array];
    return atom;
}
+ (NSArray<SGMP4Atom *> *)atomsWithData:(NSData *)data { return SGMP4Parse(data, 0, data.length, NO); }

- (SGMP4Atom *)childOfType:(uint32_t)type {
    for (SGMP4Atom *child in self.children)
        if (child.type == type) return child;
    return nil;
}
- (SGMP4Atom *)descendantOfTypes:(NSArray<NSNumber *> *)types {
    SGMP4Atom *atom = self;
    for (NSNumber *type in types) {
        atom = [atom childOfType:type.unsignedIntValue];
        if (!atom) return nil;
    }
    return atom;
}
- (NSData *)dataValue {
    if (self.payload.length > 8) return [self.payload subdataWithRange:NSMakeRange(8, self.payload.length - 8)];
    return self.payload;
}
@end

// Container atoms whose bytes are further atoms. Every item under ilst is one too, whatever its name.
static BOOL SGMP4Container(uint32_t type, BOOL insideIlst) {
    if (insideIlst) return YES;
    switch (type) {
        case 'moov': case 'trak': case 'mdia': case 'minf': case 'stbl':
        case 'udta': case 'meta': case 'ilst': case 'edts': case 'dinf':
        case 'mvex': case 'moof': case 'traf': case 'mfra': case 'skip':
            return YES;
        default:
            return NO;
    }
}

// Parses the atoms in `data` between `location` and `end`. `insideIlst` makes every atom a container,
// `meta` keeps its four byte version/flags word as the prefix.
static NSArray<SGMP4Atom *> *SGMP4Parse(NSData *data, NSUInteger location, NSUInteger end, BOOL insideIlst) {
    NSMutableArray<SGMP4Atom *> *atoms = [NSMutableArray array];
    const uint8_t *b = data.bytes;
    NSUInteger at = location;
    while (at + 8 <= end) {
        uint64_t size = SGBE32(b + at);
        uint32_t type = SGBE32(b + at + 4);
        NSUInteger header = 8;
        if (size == 1) {
            if (at + 16 > end) break;
            size = SGBE64(b + at + 8);
            header = 16;
        } else if (size == 0) {
            size = end - at;
        }
        if (size < header || at + size > end) break;
        SGMP4Atom *atom = [SGMP4Atom atomWithType:type];
        NSUInteger body = at + header;
        NSUInteger bodyEnd = at + (NSUInteger)size;
        if (type == 'meta' && bodyEnd - body >= 4) {
            atom.prefix = [data subdataWithRange:NSMakeRange(body, 4)];
            body += 4;
        }
        if (SGMP4Container(type, insideIlst)) {
            [atom.children addObjectsFromArray:SGMP4Parse(data, body, bodyEnd, type == 'ilst')];
        } else if (bodyEnd > body) {
            atom.payload = [data subdataWithRange:NSMakeRange(body, bodyEnd - body)];
        }
        [atoms addObject:atom];
        at = bodyEnd;
    }
    return atoms;
}

// Serialises an atom back to bytes, children first, so a changed child changes every size above it.
static NSData *SGMP4Serialize(SGMP4Atom *atom) {
    NSMutableData *body = [NSMutableData data];
    if (atom.prefix.length) [body appendData:atom.prefix];
    for (SGMP4Atom *child in atom.children) [body appendData:SGMP4Serialize(child)];
    if (atom.payload.length) [body appendData:atom.payload];
    if (body.length > UINT32_MAX - 8) return nil;
    NSMutableData *out = [NSMutableData dataWithCapacity:body.length + 8];
    SGAppendBE32(out, (uint32_t)(body.length + 8));
    SGAppendBE32(out, atom.type);
    [out appendData:body];
    return out;
}

static uint32_t SGMP4Type(NSString *name) { return SGFourCCValue(name); }

#pragma mark - text helpers

static NSString *SGTagText(NSString *text) {
    text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return text.length ? text : nil;
}

static NSInteger SGTagLeadingNumber(NSString *text) {
    NSCharacterSet *digits = NSCharacterSet.decimalDigitCharacterSet;
    NSUInteger i = 0;
    while (i < text.length && ![digits characterIsMember:[text characterAtIndex:i]]) i++;
    NSInteger value = 0;
    while (i < text.length && [digits characterIsMember:[text characterAtIndex:i]]) {
        value = value * 10 + ([text characterAtIndex:i] - '0');
        i++;
    }
    return value;
}

typedef NS_ENUM(NSInteger, SGTagStream) { SGTagStreamID3, SGTagStreamMP4, SGTagStreamFLAC, SGTagStreamWAV, SGTagStreamOther };

static SGTagStream SGTagStreamOfData(NSData *data) {
    const uint8_t *b = data.bytes;
    if (data.length >= 3 && memcmp(b, "ID3", 3) == 0) return SGTagStreamID3;
    if (data.length >= 12 && memcmp(b + 4, "ftyp", 4) == 0) return SGTagStreamMP4;
    if (data.length >= 4 && memcmp(b, "fLaC", 4) == 0) return SGTagStreamFLAC;
    if (data.length >= 12 && memcmp(b, "RIFF", 4) == 0 && memcmp(b + 8, "WAVE", 4) == 0) return SGTagStreamWAV;
    return SGTagStreamOther;
}

// MPEG audio frame at `at`: its bitrate in bits per second, or 0 when there is no frame there. Layer
// III's table is the one MP3s use; the check is only enough to tell a frame from anything else.
static uint32_t SGMpegBitrate(const uint8_t *b, NSUInteger length, NSUInteger at) {
    if (at + 4 > length || b[at] != 0xff || (b[at + 1] & 0xe0) != 0xe0) return 0;
    int version = (b[at + 1] >> 3) & 3;      // 3 = MPEG1, 2 = MPEG2, 0 = MPEG2.5
    int layer = (b[at + 1] >> 1) & 3;        // 1 = Layer III
    int index = (b[at + 2] >> 4) & 15;
    if (!version || !layer || index == 0 || index == 15) return 0;
    static const int mpeg1[16] = { 0, 32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320, 0 };
    static const int mpeg2[16] = { 0, 8, 16, 24, 32, 40, 48, 56, 64, 80, 96, 112, 128, 144, 160, 0 };
    int kbps = version == 3 ? mpeg1[index] : mpeg2[index];
    if (layer != 1) kbps = kbps / 2;   // Layers I and II share the table differently; this is close enough for a length
    return (uint32_t)kbps * 1000;
}

// The length of an MP4 file from its mdhd atoms: the largest duration/timescale of its tracks.
static double SGMP4Duration(NSData *data) {
    NSArray<SGMP4Atom *> *top = SGMP4Parse(data, 0, data.length, NO);
    double longest = 0;
    for (SGMP4Atom *atom in top) {
        if (atom.type != 'moov') continue;
        SGMP4Atom *mvhd = [atom childOfType:'mvhd'];
        if (mvhd.payload.length >= 20) {
            const uint8_t *b = mvhd.payload.bytes;
            int version = b[0];
            uint32_t timescale = version == 1 ? SGBE32(b + 20) : SGBE32(b + 12);
            uint64_t duration = version == 1 ? SGBE64(b + 24) : SGBE32(b + 16);
            if (timescale) longest = MAX(longest, (double)duration / timescale);
        }
        for (SGMP4Atom *trak in atom.children) {
            if (trak.type != 'trak') continue;
            SGMP4Atom *mdhd = [[trak childOfType:'mdia'] childOfType:'mdhd'];
            if (!mdhd.payload.length) continue;
            const uint8_t *b = mdhd.payload.bytes;
            int version = b[0];
            uint32_t timescale = version == 1 ? SGBE32(b + 20) : SGBE32(b + 12);
            uint64_t duration = version == 1 ? SGBE64(b + 24) : SGBE32(b + 16);
            if (timescale) longest = MAX(longest, (double)duration / timescale);
        }
    }
    return longest;
}

#pragma mark - SGLocalTags

@implementation SGLocalTags

+ (instancetype)tagsForFile:(NSURL *)file {
    SGLocalTags *tags = [SGLocalTags new];
    NSString *extension = file.pathExtension.lowercaseString;
    tags.format = extension.length ? extension.uppercaseString : nil;
    NSData *data = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:NULL];
    if (!data.length) {
        tags.readOnlyReason = @"The file can't be read.";
        return tags;
    }
    tags.writable = NO;
    switch (SGTagStreamOfData(data)) {
        case SGTagStreamID3:
            [self readID3:data into:tags];
            break;
        case SGTagStreamMP4:
            [self readMP4:data into:tags];
            break;
        case SGTagStreamFLAC:
            [self readFLAC:data into:tags];
            tags.readOnlyReason = @"The tags of .flac files can't be edited here.";
            break;
        case SGTagStreamWAV:
            [self readWAV:data into:tags];
            tags.readOnlyReason = [NSString stringWithFormat:@"The tags of .%@ files can't be edited here.", extension];
            break;
        case SGTagStreamOther:
            if ([extension isEqualToString:@"mp3"]) {
                [self readID3:data into:tags];   // no tag yet: writable, and writing adds one
            } else if ([extension isEqualToString:@"m4a"] || [extension isEqualToString:@"mp4"] ||
                       [extension isEqualToString:@"m4b"] || [extension isEqualToString:@"alac"]) {
                [self readMP4:data into:tags];
            } else {
                tags.readOnlyReason = [NSString stringWithFormat:@"The tags of .%@ files can't be edited here.", extension];
            }
            break;
    }
    if (tags.duration > 0) tags.bitRate = (double)data.length * 8.0 / tags.duration;
    tags.hasCover = tags.cover.length > 0;
    return tags;
}

+ (void)readID3:(NSData *)data into:(SGLocalTags *)tags {
    SGID3Tag *tag = [SGID3Tag tagWithData:data];
    tags.extended = tag.present && tag.frames.count > 6;
    tags.readOnlyReason = tag.problem;
    if (tag.present && (tag.major == 3 || tag.major == 4) && !tag.problem) tags.writable = YES;
    if (!tag.present) tags.writable = YES;

    tags.title = [tag textForIdentifier:@"TIT2"];
    tags.artist = [tag textForIdentifier:@"TPE1"];
    tags.album = [tag textForIdentifier:@"TALB"];
    tags.albumArtist = [tag textForIdentifier:@"TPE2"];
    tags.genre = [tag textForIdentifier:@"TCON"];
    tags.lyrics = [tag textForIdentifier:@"USLT"];
    NSString *year = [tag textForIdentifier:@"TDRC"] ?: [tag textForIdentifier:@"TYER"];
    if (!year) year = [tag textForIdentifier:@"TDAT"];
    tags.year = SGTagLeadingNumber(year);
    NSString *track = [tag textForIdentifier:@"TRCK"];
    tags.trackNumber = SGTagLeadingNumber(track);
    NSRange slash = [track rangeOfString:@"/"];
    if (slash.location != NSNotFound) tags.trackCount = SGTagLeadingNumber([track substringFromIndex:slash.location + 1]);
    tags.discNumber = SGTagLeadingNumber([tag textForIdentifier:@"TPOS"]);
    NSString *length = [tag textForIdentifier:@"TLEN"];
    if (length.length) tags.duration = SGTagLeadingNumber(length) / 1000.0;
    if (!tags.duration) {
        uint32_t bitrate = SGMpegBitrate(data.bytes, data.length, (NSUInteger)tag.audioStart);
        if (bitrate) tags.duration = (double)(data.length - tag.audioStart) * 8.0 / bitrate;
    }
    tags.cover = [tag artwork];
    NSString *content = [tag textForIdentifier:@"TCON"] ?: @"";
    tags.ratedExplicit = [content.lowercaseString containsString:@"explicit"] || [content containsString:@"(4)"];
}

+ (void)readMP4:(NSData *)data into:(SGLocalTags *)tags {
    NSArray<SGMP4Atom *> *top = SGMP4Parse(data, 0, data.length, NO);
    SGMP4Atom *moov = nil;
    for (SGMP4Atom *atom in top)
        if (atom.type == 'moov') moov = atom;
    tags.writable = YES;
    if (!moov) {
        tags.writable = NO;
        tags.readOnlyReason = @"The file's tag is damaged.";
        return;
    }
    if ([moov childOfType:'mvex']) {
        tags.writable = NO;
        tags.readOnlyReason = @"This file is a fragmented MP4, which can't be edited here.";
    }
    SGMP4Atom *ilst = [[[moov childOfType:'udta'] childOfType:'meta'] childOfType:'ilst'];
    tags.extended = ilst.children.count > 8;
    for (SGMP4Atom *item in ilst.children) {
        NSString *name = SGFourCC(item.type);
        SGMP4Atom *dataAtom = [item childOfType:'data'];
        NSData *value = [dataAtom dataValue];
        if (!value.length) continue;
        if ([name isEqualToString:@"©nam"]) tags.title = SGTagText([[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding]);
        else if ([name isEqualToString:@"©ART"]) tags.artist = SGTagText([[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding]);
        else if ([name isEqualToString:@"©alb"]) tags.album = SGTagText([[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding]);
        else if ([name isEqualToString:@"aART"]) tags.albumArtist = SGTagText([[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding]);
        else if ([name isEqualToString:@"©gen"]) tags.genre = SGTagText([[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding]);
        else if ([name isEqualToString:@"©day"]) tags.year = SGTagLeadingNumber([[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding]);
        else if ([name isEqualToString:@"©lyr"]) tags.lyrics = SGTagText([[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding]);
        else if ([name isEqualToString:@"trkn"] && value.length >= 4) {
            const uint8_t *b = value.bytes;
            tags.trackNumber = SGBE16(b + 2);
            if (value.length >= 6) tags.trackCount = SGBE16(b + 4);
        } else if ([name isEqualToString:@"disk"] && value.length >= 4) {
            tags.discNumber = SGBE16(value.bytes + 2);
        } else if ([name isEqualToString:@"covr"]) {
            tags.cover = value;
        } else if ([name isEqualToString:@"cpil"] || [name isEqualToString:@"rtng"]) {
            const uint8_t *flag = value.bytes;
            if (value.length && flag[0]) tags.ratedExplicit = YES;
        } else if ([name isEqualToString:@"gnre"] && value.length >= 2) {
            tags.genre = tags.genre ?: [NSString stringWithFormat:@"%u", SGBE16(value.bytes)];
        }
    }
    tags.duration = SGMP4Duration(data);
}

+ (void)readFLAC:(NSData *)data into:(SGLocalTags *)tags {
    const uint8_t *b = data.bytes;
    NSUInteger at = 4;
    while (at + 4 <= data.length) {
        BOOL last = b[at] & 0x80;
        uint8_t type = b[at] & 0x7f;
        NSUInteger length = SGBE24(b + at + 1);
        NSUInteger body = at + 4;
        if (body + length > data.length) break;
        if (type == 0 && length >= 18) {   // STREAMINFO
            const uint8_t *s = b + body;
            uint32_t rate = ((uint32_t)s[10] << 12) | ((uint32_t)s[11] << 4) | (s[12] >> 4);
            uint64_t samples = ((uint64_t)(s[13] & 0x0f) << 32) | ((uint64_t)s[14] << 24) |
                               ((uint64_t)s[15] << 16) | ((uint64_t)s[16] << 8) | s[17];
            if (rate) tags.duration = (double)samples / rate;
        } else if (type == 4) {   // VORBIS_COMMENT
            const uint8_t *c = b + body;
            NSUInteger end = body + length;
            NSUInteger p = body;
            if (p + 4 <= end) {
                uint32_t vendor = c[0] | (c[1] << 8) | (c[2] << 16) | ((uint32_t)c[3] << 24);
                p += 4 + vendor;
                if (p + 4 <= end) {
                    uint32_t count = c[p - body] | (c[p - body + 1] << 8) | (c[p - body + 2] << 16) | ((uint32_t)c[p - body + 3] << 24);
                    p += 4;
                    for (uint32_t i = 0; i < count && p + 4 <= end; i++) {
                        uint32_t n = c[p - body] | (c[p - body + 1] << 8) | (c[p - body + 2] << 16) | ((uint32_t)c[p - body + 3] << 24);
                        p += 4;
                        if (p + n > end) break;
                        NSString *line = [[NSString alloc] initWithBytes:c + p - body length:n encoding:NSUTF8StringEncoding];
                        p += n;
                        NSRange equals = [line rangeOfString:@"="];
                        if (!equals.location) continue;
                        NSString *key = [line substringToIndex:equals.location].uppercaseString;
                        NSString *value = [line substringFromIndex:equals.location + 1];
                        if ([key isEqualToString:@"TITLE"]) tags.title = value;
                        else if ([key isEqualToString:@"ARTIST"]) tags.artist = value;
                        else if ([key isEqualToString:@"ALBUM"]) tags.album = value;
                        else if ([key isEqualToString:@"ALBUMARTIST"]) tags.albumArtist = value;
                        else if ([key isEqualToString:@"GENRE"]) tags.genre = value;
                        else if ([key isEqualToString:@"DATE"]) tags.year = SGTagLeadingNumber(value);
                        else if ([key isEqualToString:@"TRACKNUMBER"]) tags.trackNumber = SGTagLeadingNumber(value);
                        else if ([key isEqualToString:@"LYRICS"]) tags.lyrics = value;
                    }
                }
            }
        }
        at = body + length;
        if (last) break;
    }
}

+ (void)readWAV:(NSData *)data into:(SGLocalTags *)tags {
    const uint8_t *b = data.bytes;
    NSUInteger at = 12;
    uint32_t byteRate = 0;
    while (at + 8 <= data.length) {
        uint32_t length = b[at + 4] | (b[at + 5] << 8) | (b[at + 6] << 16) | ((uint32_t)b[at + 7] << 24);
        NSUInteger body = at + 8;
        if (body + length > data.length) break;
        if (memcmp(b + at, "fmt ", 4) == 0 && length >= 16) byteRate = b[body + 8] | (b[body + 9] << 8) | (b[body + 10] << 16) | ((uint32_t)b[body + 11] << 24);
        if (memcmp(b + at, "data", 4) == 0 && byteRate) tags.duration = (double)length / byteRate;
        at = body + length + (length & 1);
    }
}

#pragma mark - writing

- (NSString *)writeToFile:(NSURL *)file cover:(NSData *)cover {
    if (!self.writable) return self.readOnlyReason ?: @"The tags of this file can't be edited here.";
    NSData *data = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:NULL];
    if (!data.length) return @"The file can't be read.";
    NSData *written = nil;
    switch (SGTagStreamOfData(data)) {
        case SGTagStreamID3:
        case SGTagStreamOther:
            written = [self ID3FileFrom:data cover:cover];
            break;
        case SGTagStreamMP4:
            written = [self MP4FileFrom:data cover:cover];
            break;
        default:
            return self.readOnlyReason ?: @"The tags of this file can't be edited here.";
    }
    if (!written) return @"The file's layout can't be changed here.";
    // Written beside the file and moved over it, so a failure leaves the song as it was. The suffix is
    // Chroma's (.%@.%@.sgtmp).
    NSString *temporary = [NSString stringWithFormat:@".%@.%@.sgtmp", file.lastPathComponent, NSProcessInfo.processInfo.globallyUniqueString];
    NSURL *tempURL = [file.URLByDeletingLastPathComponent URLByAppendingPathComponent:temporary];
    NSError *error = nil;
    if (![written writeToURL:tempURL options:NSDataWritingAtomic error:&error])
        return @"The folder can't be written to.";
    if (![NSFileManager.defaultManager replaceItemAtURL:file withItemAtURL:tempURL backupItemName:nil
                                                options:0 resultingItemURL:nil error:&error]) {
        [NSFileManager.defaultManager removeItemAtURL:tempURL error:NULL];
        return @"The file couldn't be written.";
    }
    return nil;
}

// A text frame for v2.3/2.4: UTF-16 with a BOM (encoding 1), which every reader of either version takes.
static NSData *SGID3TextFrame(NSString *identifier, NSString *text, int major) {
    NSMutableData *payload = [NSMutableData data];
    uint8_t encoding = 1;
    [payload appendBytes:&encoding length:1];
    const uint8_t bom[2] = { 0xff, 0xfe };
    [payload appendBytes:bom length:2];
    [payload appendData:[text dataUsingEncoding:NSUTF16LittleEndianStringEncoding]];
    const uint8_t end[2] = { 0, 0 };
    [payload appendBytes:end length:2];
    NSMutableData *frame = [NSMutableData data];
    [frame appendData:[identifier dataUsingEncoding:NSISOLatin1StringEncoding]];
    if (major == 4) SGAppendSyncsafe32(frame, (uint32_t)payload.length);
    else SGAppendBE32(frame, (uint32_t)payload.length);
    const uint8_t flags[2] = { 0, 0 };
    [frame appendBytes:flags length:2];
    [frame appendData:payload];
    return frame;
}

static NSData *SGID3PictureFrame(NSData *image) {
    BOOL png = image.length >= 8 && memcmp(image.bytes + 1, "PNG", 3) == 0;
    NSMutableData *payload = [NSMutableData data];
    uint8_t encoding = 0;
    [payload appendBytes:&encoding length:1];
    [payload appendData:[(png ? @"image/png" : @"image/jpeg") dataUsingEncoding:NSISOLatin1StringEncoding]];
    uint8_t zero = 0, type = 3;
    [payload appendBytes:&zero length:1];
    [payload appendBytes:&type length:1];
    [payload appendBytes:&zero length:1];   // empty description
    [payload appendData:image];
    NSMutableData *frame = [NSMutableData data];
    [frame appendData:[@"APIC" dataUsingEncoding:NSISOLatin1StringEncoding]];
    SGAppendBE32(frame, (uint32_t)payload.length);
    const uint8_t flags[2] = { 0, 0 };
    [frame appendBytes:flags length:2];
    [frame appendData:payload];
    return frame;
}

- (NSData *)ID3FileFrom:(NSData *)data cover:(NSData *)cover {
    SGID3Tag *tag = [SGID3Tag tagWithData:data];
    if (tag.major == 2) return nil;
    int major = tag.present && tag.major == 4 ? 4 : 3;
    NSMutableDictionary<NSString *, NSData *> *replace = [NSMutableDictionary dictionary];
    void (^put)(NSString *, NSString *) = ^(NSString *identifier, NSString *value) {
        if (value.length) replace[identifier] = SGID3TextFrame(identifier, value, major);
    };
    put(@"TIT2", self.title);
    put(@"TPE1", self.artist);
    put(@"TALB", self.album);
    put(@"TPE2", self.albumArtist);
    put(@"TCON", self.genre);
    put(@"USLT", self.lyrics);
    if (self.year > 0) put(major == 4 ? @"TDRC" : @"TYER", [NSString stringWithFormat:@"%ld", (long)self.year]);
    if (self.trackNumber > 0)
        put(@"TRCK", self.trackCount > 0 ? [NSString stringWithFormat:@"%ld/%ld", (long)self.trackNumber, (long)self.trackCount]
                                        : [NSString stringWithFormat:@"%ld", (long)self.trackNumber]);
    if (self.discNumber > 0) put(@"TPOS", [NSString stringWithFormat:@"%ld", (long)self.discNumber]);
    if (cover) replace[@"APIC"] = cover.length ? SGID3PictureFrame(cover) : [NSData data];

    NSMutableArray<NSData *> *frames = [NSMutableArray array];
    NSMutableSet<NSString *> *done = [NSMutableSet set];
    for (SGID3Frame *frame in tag.frames) {
        NSData *replacement = replace[frame.identifier];
        if (replacement) {
            if (replacement.length) [frames addObject:replacement];
            [done addObject:frame.identifier];
            continue;
        }
        NSMutableData *raw = [NSMutableData data];
        [raw appendData:[frame.identifier dataUsingEncoding:NSISOLatin1StringEncoding]];
        if (major == 4) SGAppendSyncsafe32(raw, (uint32_t)frame.raw.length);
        else SGAppendBE32(raw, (uint32_t)frame.raw.length);
        uint8_t flags[2] = { (uint8_t)(frame.flags >> 8), (uint8_t)frame.flags };
        [raw appendBytes:flags length:2];
        [raw appendData:frame.raw];
        [frames addObject:raw];
    }
    for (NSString *identifier in replace) {
        if ([done containsObject:identifier]) continue;
        if (replace[identifier].length) [frames addObject:replace[identifier]];
    }

    NSMutableData *body = [NSMutableData data];
    for (NSData *frame in frames) [body appendData:frame];
    NSUInteger padding = 1024;
    [body increaseLengthBy:padding];
    if (body.length > 64 * 1024 * 1024) return nil;

    NSMutableData *out = [NSMutableData data];
    [out appendBytes:"ID3" length:3];
    uint8_t version[2] = { (uint8_t)major, 0 };
    [out appendBytes:version length:2];
    uint8_t headerFlags = 0;
    [out appendBytes:&headerFlags length:1];
    SGAppendSyncsafe32(out, (uint32_t)body.length);
    [out appendData:body];
    if (tag.audioStart < data.length) [out appendData:[data subdataWithRange:NSMakeRange((NSUInteger)tag.audioStart, data.length - (NSUInteger)tag.audioStart)]];
    return out;
}

// A `data` atom for one metadata value: type 1 (UTF-8) and an empty locale before the text.
static SGMP4Atom *SGMP4TextData(NSString *text) {
    SGMP4Atom *data = [SGMP4Atom atomWithType:'data'];
    NSMutableData *payload = [NSMutableData data];
    SGAppendBE32(payload, 1);
    SGAppendBE32(payload, 0);
    [payload appendData:[text dataUsingEncoding:NSUTF8StringEncoding]];
    data.payload = payload;
    return data;
}

static SGMP4Atom *SGMP4Item(NSString *name, SGMP4Atom *data) {
    SGMP4Atom *item = [SGMP4Atom atomWithType:SGMP4Type(name)];
    [item.children addObject:data];
    return item;
}

// Rebuilds the ilst with this tag's fields: every item it changes is replaced, the others are kept.
static void SGMP4RewriteIlst(SGMP4Atom *ilst, SGLocalTags *tags, NSData *cover) {
    NSMutableDictionary<NSString *, SGMP4Atom *> *replace = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *removed = [NSMutableSet set];
    void (^put)(NSString *, NSString *) = ^(NSString *name, NSString *value) {
        if (value.length) replace[name] = SGMP4Item(name, SGMP4TextData(value));
    };
    put(@"©nam", tags.title);
    put(@"©ART", tags.artist);
    put(@"©alb", tags.album);
    put(@"aART", tags.albumArtist);
    put(@"©gen", tags.genre);
    put(@"©lyr", tags.lyrics);
    if (tags.year > 0) put(@"©day", [NSString stringWithFormat:@"%ld", (long)tags.year]);
    if (tags.trackNumber > 0) {
        SGMP4Atom *data = [SGMP4Atom atomWithType:'data'];
        NSMutableData *payload = [NSMutableData data];
        SGAppendBE32(payload, 0);
        SGAppendBE32(payload, 0);
        uint8_t bytes[8] = { 0, 0, (uint8_t)(tags.trackNumber >> 8), (uint8_t)tags.trackNumber,
                            (uint8_t)(tags.trackCount >> 8), (uint8_t)tags.trackCount, 0, 0 };
        [payload appendBytes:bytes length:8];
        data.payload = payload;
        replace[@"trkn"] = SGMP4Item(@"trkn", data);
    }
    if (tags.discNumber > 0) {
        SGMP4Atom *data = [SGMP4Atom atomWithType:'data'];
        NSMutableData *payload = [NSMutableData data];
        SGAppendBE32(payload, 0);
        SGAppendBE32(payload, 0);
        uint8_t bytes[4] = { 0, 0, (uint8_t)(tags.discNumber >> 8), (uint8_t)tags.discNumber };
        [payload appendBytes:bytes length:4];
        data.payload = payload;
        replace[@"disk"] = SGMP4Item(@"disk", data);
    }
    if (cover) {
        if (!cover.length) {
            [removed addObject:@"covr"];
        } else {
            SGMP4Atom *data = [SGMP4Atom atomWithType:'data'];
            NSMutableData *payload = [NSMutableData data];
            BOOL png = cover.length >= 8 && memcmp(cover.bytes + 1, "PNG", 3) == 0;
            SGAppendBE32(payload, png ? 14 : 13);
            SGAppendBE32(payload, 0);
            [payload appendData:cover];
            data.payload = payload;
            replace[@"covr"] = SGMP4Item(@"covr", data);
        }
    }

    NSMutableArray<SGMP4Atom *> *items = [NSMutableArray array];
    NSMutableSet<NSString *> *done = [NSMutableSet set];
    for (SGMP4Atom *item in ilst.children) {
        NSString *name = SGFourCC(item.type);
        if ([replace objectForKey:name]) {
            [items addObject:replace[name]];
            [done addObject:name];
        } else if ([removed containsObject:name]) {
            // dropped
        } else {
            [items addObject:item];
        }
    }
    for (NSString *name in replace) {
        if ([done containsObject:name]) continue;
        [items addObject:replace[name]];
    }
    ilst.children = items;
}

// Adds `delta` to every chunk offset under `atom`: stco's 32 bit entries, co64's 64 bit ones.
static void SGMP4ShiftChunks(SGMP4Atom *atom, int64_t delta) {
    for (SGMP4Atom *child in atom.children) {
        if (child.type == 'stco' && child.payload.length >= 8) {
            NSMutableData *payload = [child.payload mutableCopy];
            uint8_t *b = payload.mutableBytes;
            uint32_t count = SGBE32(b + 4);
            for (uint32_t i = 0; i < count && 8 + (i + 1) * 4 <= payload.length; i++) {
                uint32_t value = SGBE32(b + 8 + i * 4);
                int64_t shifted = (int64_t)value + delta;
                if (shifted < 0) continue;
                b[8 + i * 4] = (uint8_t)(shifted >> 24);
                b[9 + i * 4] = (uint8_t)(shifted >> 16);
                b[10 + i * 4] = (uint8_t)(shifted >> 8);
                b[11 + i * 4] = (uint8_t)shifted;
            }
            child.payload = payload;
        } else if (child.type == 'co64' && child.payload.length >= 8) {
            NSMutableData *payload = [child.payload mutableCopy];
            uint8_t *b = payload.mutableBytes;
            uint32_t count = SGBE32(b + 4);
            for (uint32_t i = 0; i < count && 8 + (i + 1) * 8 <= payload.length; i++) {
                uint64_t value = SGBE64(b + 8 + i * 8);
                uint64_t shifted = value + delta;
                b[8 + i * 8] = (uint8_t)(shifted >> 56);
                b[9 + i * 8] = (uint8_t)(shifted >> 48);
                b[10 + i * 8] = (uint8_t)(shifted >> 40);
                b[11 + i * 8] = (uint8_t)(shifted >> 32);
                b[12 + i * 8] = (uint8_t)(shifted >> 24);
                b[13 + i * 8] = (uint8_t)(shifted >> 16);
                b[14 + i * 8] = (uint8_t)(shifted >> 8);
                b[15 + i * 8] = (uint8_t)shifted;
            }
            child.payload = payload;
        } else {
            SGMP4ShiftChunks(child, delta);
        }
    }
}

- (NSData *)MP4FileFrom:(NSData *)data cover:(NSData *)cover {
    NSArray<SGMP4Atom *> *top = SGMP4Parse(data, 0, data.length, NO);
    NSUInteger moovIndex = NSNotFound, mdatIndex = NSNotFound;
    for (NSUInteger i = 0; i < top.count; i++) {
        if (top[i].type == 'moov') moovIndex = i;
        if (top[i].type == 'mdat' && mdatIndex == NSNotFound) mdatIndex = i;
    }
    if (moovIndex == NSNotFound) return nil;
    SGMP4Atom *moov = top[moovIndex];
    if ([moov childOfType:'mvex']) return nil;
    // Chunk offsets point past moov only when moov comes first; the other layout would need every
    // offset rewritten against a moving mdat, which is the "layout can't be changed here" case.
    if (mdatIndex != NSNotFound && mdatIndex < moovIndex) return nil;

    SGMP4Atom *udta = [moov childOfType:'udta'];
    if (!udta) {
        udta = [SGMP4Atom atomWithType:'udta'];
        [moov.children addObject:udta];
    }
    SGMP4Atom *meta = [udta childOfType:'meta'];
    if (!meta) {
        meta = [SGMP4Atom atomWithType:'meta'];
        NSMutableData *prefix = [NSMutableData data];
        SGAppendBE32(prefix, 0);
        meta.prefix = prefix;
        [udta.children addObject:meta];
    }
    SGMP4Atom *ilst = [meta childOfType:'ilst'];
    if (!ilst) {
        ilst = [SGMP4Atom atomWithType:'ilst'];
        [meta.children addObject:ilst];
    }
    SGMP4RewriteIlst(ilst, self, cover);

    NSData *oldMoov = SGMP4Serialize(moov);
    if (!oldMoov) return nil;
    // The old moov's length is read from the original bytes, so delta is exactly what the rewrite added.
    NSUInteger at = 0;
    uint64_t oldSize = 0;
    const uint8_t *b = data.bytes;
    while (at + 8 <= data.length) {
        uint64_t size = SGBE32(b + at);
        uint32_t type = SGBE32(b + at + 4);
        NSUInteger header = 8;
        if (size == 1) { size = SGBE64(b + at + 8); header = 16; }
        else if (size == 0) size = data.length - at;
        if (type == 'moov') { oldSize = size; break; }
        if (size < header) break;
        at += (NSUInteger)size;
    }
    if (!oldSize) return nil;
    int64_t delta = (int64_t)oldMoov.length - (int64_t)oldSize;
    if (delta) SGMP4ShiftChunks(moov, delta);
    NSData *newMoov = SGMP4Serialize(moov);
    if (!newMoov) return nil;

    NSMutableData *out = [NSMutableData data];
    for (NSUInteger i = 0; i < top.count; i++) {
        if (i == moovIndex) [out appendData:newMoov];
        else [out appendData:SGMP4Serialize(top[i])];
    }
    return out;
}
@end
