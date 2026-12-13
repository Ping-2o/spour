// Kugou, the Chinese catalogue's word timing. Its search takes a name and a length and answers
// candidates; each candidate's id and accesskey fetch a KRC, which is a zlib stream XORed with a
// fixed key under a "krc1" header. A KRC times every word inside a line, which is what earns it a
// place above the line-timed sources. Mandarin is written without spaces, so each timed piece is a
// word of its own where the text is an unspaced script.
#import "Core/SGCore.h"
#import "LyricsSources.h"
#import <zlib.h>

static NSString *const kSearch = @"https://krcs.kugou.com/search";
static NSString *const kDownload = @"https://lyrics.kugou.com/download";
// A Kugou recording is only taken when its length is this close to the track's.
static const NSInteger kLengthSlack = 4;
static const NSUInteger kTriedCandidates = 3;

static NSDictionary<NSString *, NSString *> *headers(void) {
    // The endpoint answers a plain client string, and the mobile one it expects.
    return @{@"User-Agent": @"Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"};
}

// A KRC is "krc1", then the zlib stream XORed byte by byte with this key.
static const uint8_t kKRCKey[16] = {0x40, 0x47, 0x61, 0x77, 0x5e, 0x32, 0x74, 0x47,
                                   0x51, 0x36, 0x31, 0x2d, 0xce, 0xd2, 0x6e, 0x69};

static NSData *inflateData(NSData *deflated) {
    if (!deflated.length) return nil;
    z_stream stream = {0};
    if (inflateInit(&stream) != Z_OK) return nil;
    stream.next_in = (Bytef *)deflated.bytes;
    stream.avail_in = (uInt)deflated.length;
    NSMutableData *out = [NSMutableData data];
    uint8_t buffer[16384];
    int status = Z_OK;
    while (status == Z_OK) {
        stream.next_out = buffer;
        stream.avail_out = sizeof buffer;
        status = inflate(&stream, Z_NO_FLUSH);
        if (status != Z_OK && status != Z_STREAM_END) break;
        [out appendBytes:buffer length:sizeof buffer - stream.avail_out];
    }
    inflateEnd(&stream);
    return status == Z_STREAM_END ? out : nil;
}

// The content field is base64 of a KRC: "krc1", then the XORed zlib stream. A field that is not
// that shape is taken as the text itself, so a server that stops encrypting still reads.
static NSString *textFromKRC(NSString *content) {
    if (!content.length) return nil;
    NSData *raw = [[NSData alloc] initWithBase64EncodedString:content
                                                     options:NSDataBase64DecodingIgnoreUnknownCharacters];
    if (raw.length > 4 && !memcmp(raw.bytes, "krc1", 4)) {
        NSMutableData *plain = [NSMutableData dataWithLength:raw.length - 4];
        const uint8_t *bytes = raw.bytes;
        uint8_t *out = plain.mutableBytes;
        for (NSUInteger i = 4; i < raw.length; i++) out[i - 4] = bytes[i] ^ kKRCKey[(i - 4) % sizeof kKRCKey];
        NSData *inflated = inflateData(plain);
        return inflated.length ? [[NSString alloc] initWithData:inflated encoding:NSUTF8StringEncoding] : nil;
    }
    return content;
}

// [43060,3600]<0,120,0>To <120,330,0>seize <450,420,0>everything …
// A line's start and length, then each piece's offset into the line and its length before its text.
static NSArray<SGKaraokeLine *> *linesFromKRC(NSString *krc) {
    static NSRegularExpression *header, *piece;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        header = [NSRegularExpression regularExpressionWithPattern:@"^\\[(\\d+),(\\d+)\\]" options:0 error:nil];
        piece = [NSRegularExpression regularExpressionWithPattern:@"<(\\d+),(\\d+),-?\\d+>" options:0 error:nil];
    });
    NSMutableArray<SGKaraokeLine *> *lines = [NSMutableArray array];
    for (NSString *row in [krc componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSTextCheckingResult *head = [header firstMatchInString:row options:0 range:NSMakeRange(0, row.length)];
        if (!head) continue;
        NSInteger lineStart = [row substringWithRange:[head rangeAtIndex:1]].integerValue;
        NSInteger lineLength = [row substringWithRange:[head rangeAtIndex:2]].integerValue;
        NSRange rest = NSMakeRange(NSMaxRange(head.range), row.length - NSMaxRange(head.range));
        NSArray<NSTextCheckingResult *> *pieces = [piece matchesInString:row options:0 range:rest];
        NSMutableArray<SGKaraokeWord *> *words = [NSMutableArray array];
        SGKaraokeWord *open = nil;
        BOOL spaced = YES;   // a space has gone by, so the next word is not joined to the last
        for (NSUInteger i = 0; i < pieces.count; i++) {
            NSUInteger from = NSMaxRange(pieces[i].range);
            NSUInteger to = i + 1 < pieces.count ? pieces[i + 1].range.location : row.length;
            NSString *raw = [row substringWithRange:NSMakeRange(from, to - from)];
            NSString *text = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            NSInteger start = lineStart + [row substringWithRange:[pieces[i] rangeAtIndex:1]].integerValue;
            NSInteger end = start + [row substringWithRange:[pieces[i] rangeAtIndex:2]].integerValue;
            // As in yrc, a Chinese or Japanese syllable is a piece of its own and never spaced.
            BOOL unspaced = SGKaraokeUnspacedScript(text);
            if (text.length && open && !unspaced) {
                open.text = [open.text stringByAppendingString:text];
                open.end = end;
            } else if (text.length) {
                SGKaraokeWord *word = [SGKaraokeWord new];
                word.text = text;
                word.start = start;
                word.end = end;
                word.joined = !spaced;
                [words addObject:word];
                open = unspaced ? nil : word;
                spaced = NO;
            }
            if (raw.length > text.length || !text.length) {
                open = nil;
                spaced = YES;
            }
        }
        if (!words.count) continue;
        SGKaraokeLine *line = [SGKaraokeLine new];
        line.words = words;
        line.start = lineStart;
        line.end = lineStart + lineLength;
        [lines addObject:line];
    }
    return lines.count ? lines : nil;
}

static void tryDownload(NSArray<NSDictionary *> *candidates, NSUInteger index,
                        void (^done)(NSArray<SGKaraokeLine *> *)) {
    if (index >= candidates.count) {
        done(nil);
        return;
    }
    NSDictionary *candidate = candidates[index];
    NSString *identifier = [candidate[@"id"] description];
    NSString *accesskey = [candidate[@"accesskey"] description];
    if (!identifier.length || !accesskey.length) {
        tryDownload(candidates, index + 1, done);
        return;
    }
    NSURL *url = SGLyricsURL(kDownload, @{
        @"ver": @"1",
        @"client": @"pc",
        @"id": identifier,
        @"accesskey": accesskey,
        @"fmt": @"krc",
        @"charset": @"utf8",
    });
    SGLyricsGetJSON(url, headers(), ^(id root) {
        NSString *content = [root isKindOfClass:NSDictionary.class] && [root[@"content"] isKindOfClass:NSString.class]
            ? root[@"content"] : nil;
        NSString *text = textFromKRC(content);
        NSArray<SGKaraokeLine *> *lines = text.length ? linesFromKRC(text) : nil;
        if (lines.count) {
            SGLog(@"kugou: candidate %@ has %lu word timed lines", identifier, (unsigned long)lines.count);
            done(lines);
        } else {
            tryDownload(candidates, index + 1, done);
        }
    });
}

SGLyricsAsk SGKugouAsk = ^(SGLyricsQuery *query, void (^done)(SGLyricsResult *result)) {
    NSString *title = query.title;
    NSString *artist = query.artist;
    NSInteger seconds = query.seconds;
    if (!title.length || !artist.length) {
        done(nil);
        return;
    }
    void (^answer)(NSArray<SGKaraokeLine *> *) = ^(NSArray<SGKaraokeLine *> *lines) {
        if (!lines.count) {
            done(nil);
            return;
        }
        SGLyricsResult *result = [SGLyricsResult new];
        result.wordTimed = result.synced = YES;
        result.karaokeLines = lines;
        done(result);
    };
    NSMutableDictionary<NSString *, NSString *> *search = [NSMutableDictionary dictionaryWithDictionary:@{
        @"ver": @"1",
        @"man": @"yes",
        @"client": @"mobi",
        @"keyword": [NSString stringWithFormat:@"%@ - %@", title, artist],
    }];
    if (seconds > 0) search[@"duration"] = @(seconds).stringValue;
    SGLyricsGetJSON(SGLyricsURL(kSearch, search), headers(), ^(id root) {
        NSArray *candidates = [root isKindOfClass:NSDictionary.class] ? root[@"candidates"] : nil;
        NSMutableArray<NSDictionary *> *fitting = [NSMutableArray array];
        for (NSDictionary *candidate in [candidates isKindOfClass:NSArray.class] ? candidates : @[]) {
            if (![candidate isKindOfClass:NSDictionary.class]) continue;
            if (seconds > 0) {
                NSInteger length = SGLyricsIntIn(candidate[@"duration"]) / 1000;
                if (length > 0 && labs(length - seconds) > kLengthSlack) continue;
            }
            NSString *singer = [candidate[@"singer"] isKindOfClass:NSString.class] ? [(NSString *)candidate[@"singer"] lowercaseString] : nil;
            NSString *lead = [artist componentsSeparatedByString:@" feat"].firstObject.lowercaseString;
            if (singer.length && lead.length && ![singer containsString:lead] && ![lead containsString:singer]) continue;
            [fitting addObject:candidate];
        }
        [fitting sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [@(labs(SGLyricsIntIn(a[@"duration"]) / 1000 - seconds))
                    compare:@(labs(SGLyricsIntIn(b[@"duration"]) / 1000 - seconds))];
        }];
        NSArray<NSDictionary *> *tried = [fitting subarrayWithRange:NSMakeRange(0, MIN(fitting.count, kTriedCandidates))];
        SGLog(@"kugou: %lu candidates for %@ by %@, trying %lu", (unsigned long)fitting.count, title, artist, (unsigned long)tried.count);
        tryDownload(tried, 0, answer);
    });
};
