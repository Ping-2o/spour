// QQ Music, word timing from its QRC lyrics. The API is one endpoint for every service: a POST
// names the module and method and carries their parameters as JSON. Search by name and length
// answers songs with an interval; the lyric call for a song id answers hex-encoded QRC, an XML
// attribute holding lines timed word by word. Where it has only plain LRC, the lines are timed by
// their starts instead.
#import "Core/SGCore.h"
#import "LyricsSources.h"

static NSString *const kAPI = @"https://u.y.qq.com/cgi-bin/musicu.fcg";
static NSString *const kReferer = @"https://y.qq.com/";
// A QQ recording is only taken when its length is this close to the track's.
static const NSInteger kLengthSlack = 4;
static const NSUInteger kTriedSongs = 3;

static NSDictionary<NSString *, NSString *> *headers(void) {
    return @{@"Referer": kReferer};
}

static id dig(id value, NSArray<NSString *> *path) {
    for (NSString *key in path) {
        if (![value isKindOfClass:NSDictionary.class]) return nil;
        value = value[key];
    }
    return value;
}

// The lyric field is hex of the XML the QRC lives in. A field that is not hex is taken as text.
static NSString *hexDecoded(NSString *hex) {
    if (!hex.length || hex.length % 2) return hex;
    NSMutableData *data = [NSMutableData dataWithCapacity:hex.length / 2];
    for (NSUInteger i = 0; i < hex.length; i += 2) {
        unichar high = [hex characterAtIndex:i], low = [hex characterAtIndex:i + 1];
        int h = high <= '9' ? high - '0' : (high | 0x20) - 'a' + 10;
        int l = low <= '9' ? low - '0' : (low | 0x20) - 'a' + 10;
        if (h < 0 || h > 15 || l < 0 || l > 15) return hex;
        uint8_t byte = (uint8_t)(h << 4 | l);
        [data appendBytes:&byte length:1];
    }
    NSString *text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    return text.length ? text : hex;
}

static NSString *unescaped(NSString *text) {
    static NSArray<NSString *> *names, *values;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[@"&quot;", @"&apos;", @"&lt;", @"&gt;", @"&amp;", @"&#10;"];
        values = @[@"\"", @"'", @"<", @">", @"&", @"\n"];
    });
    NSMutableString *out = [text mutableCopy];
    for (NSUInteger i = 0; i < names.count; i++) [out replaceOccurrencesOfString:names[i] withString:values[i] options:0 range:NSMakeRange(0, out.length)];
    return out;
}

// The QRC sits in LyricContent="…" of the XML. The attribute is unescaped, so its quotes are entities.
static NSString *qrcIn(NSString *xml) {
    NSRange open = [xml rangeOfString:@"LyricContent=\""];
    if (open.location == NSNotFound) return nil;
    NSUInteger from = NSMaxRange(open);
    NSRange close = [xml rangeOfString:@"\"" options:0 range:NSMakeRange(from, xml.length - from)];
    if (close.location == NSNotFound) return nil;
    return unescaped([xml substringWithRange:NSMakeRange(from, close.location - from)]);
}

// [43060,3600]To (43060,120)seize (43180,330)everything …
// A line's start and length, then each word's text followed by its start and length. Some servers
// time the words from the song's start and some from the line's, so the first word decides: one at
// or past the line's start is absolute, one before it is an offset into the line.
static NSArray<SGKaraokeLine *> *linesFromQRC(NSString *qrc) {
    static NSRegularExpression *header, *piece;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        header = [NSRegularExpression regularExpressionWithPattern:@"^\\[(\\d+),(\\d+)\\]" options:0 error:nil];
        piece = [NSRegularExpression regularExpressionWithPattern:@"\\((\\d+),(\\d+)\\)" options:0 error:nil];
    });
    NSMutableArray<SGKaraokeLine *> *lines = [NSMutableArray array];
    for (NSString *row in [qrc componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSTextCheckingResult *head = [header firstMatchInString:row options:0 range:NSMakeRange(0, row.length)];
        if (!head) continue;
        NSInteger lineStart = [row substringWithRange:[head rangeAtIndex:1]].integerValue;
        NSInteger lineLength = [row substringWithRange:[head rangeAtIndex:2]].integerValue;
        NSRange rest = NSMakeRange(NSMaxRange(head.range), row.length - NSMaxRange(head.range));
        NSArray<NSTextCheckingResult *> *pieces = [piece matchesInString:row options:0 range:rest];
        if (!pieces.count) continue;
        BOOL absolute = [row substringWithRange:[pieces.firstObject rangeAtIndex:1]].integerValue >= lineStart;
        NSMutableArray<SGKaraokeWord *> *words = [NSMutableArray array];
        NSUInteger textFrom = rest.location;
        for (NSTextCheckingResult *match in pieces) {
            NSString *raw = [row substringWithRange:NSMakeRange(textFrom, match.range.location - textFrom)];
            textFrom = NSMaxRange(match.range);
            NSString *text = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            if (!text.length) continue;
            NSInteger offset = [row substringWithRange:[match rangeAtIndex:1]].integerValue;
            NSInteger start = absolute ? offset : lineStart + offset;
            SGKaraokeWord *word = [SGKaraokeWord new];
            word.text = text;
            word.start = start;
            word.end = start + [row substringWithRange:[match rangeAtIndex:2]].integerValue;
            word.joined = words.count && !SGKaraokeUnspacedScript(text) &&
                [raw rangeOfCharacterFromSet:NSCharacterSet.whitespaceCharacterSet].location == NSNotFound;
            [words addObject:word];
        }
        if (!words.count) continue;
        SGKaraokeLine *line = [SGKaraokeLine new];
        line.words = words;
        line.start = lineStart;
        line.end = MAX(lineStart + lineLength, words.lastObject.end);
        [lines addObject:line];
    }
    return lines.count ? lines : nil;
}

// [00:34.30] Look — the shape every LRC has, for the songs QQ times only by the line.
static NSArray<SGKaraokeLine *> *linesFromLRC(NSString *lrc) {
    static NSRegularExpression *stamp;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        stamp = [NSRegularExpression regularExpressionWithPattern:@"^\\[(\\d{1,3}):(\\d{1,2})(?:[.:](\\d{1,3}))?\\]" options:0 error:nil];
    });
    NSMutableArray<NSDictionary *> *stamped = [NSMutableArray array];
    for (NSString *row in [lrc componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSTextCheckingResult *match = [stamp firstMatchInString:row options:0 range:NSMakeRange(0, row.length)];
        if (!match) continue;
        NSInteger minutes = [row substringWithRange:[match rangeAtIndex:1]].integerValue;
        NSInteger seconds = [row substringWithRange:[match rangeAtIndex:2]].integerValue;
        NSInteger fraction = 0;
        NSRange part = [match rangeAtIndex:3];
        if (part.location != NSNotFound) {
            NSString *digits = [row substringWithRange:part];
            fraction = digits.integerValue * (digits.length == 1 ? 100 : digits.length == 2 ? 10 : 1);
        }
        NSString *text = [[row substringFromIndex:NSMaxRange(match.range)] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        [stamped addObject:@{@"ms": @((minutes * 60 + seconds) * 1000 + fraction), @"text": text}];
    }
    if (!stamped.count) return nil;
    [stamped sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [a[@"ms"] compare:b[@"ms"]];
    }];
    NSMutableArray<NSNumber *> *starts = [NSMutableArray array];
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    for (NSDictionary *row in stamped) {
        [starts addObject:row[@"ms"]];
        [texts addObject:row[@"text"]];
    }
    return SGKaraokeEstimatedLines(starts, texts);
}

static void post(id request, void (^done)(id root)) {
    SGLyricsPostJSON([NSURL URLWithString:kAPI], headers(), request, done);
}

static void tryLyrics(NSArray<NSNumber *> *songs, NSUInteger index, void (^done)(NSArray<SGKaraokeLine *> *)) {
    if (index >= songs.count) {
        done(nil);
        return;
    }
    NSNumber *song = songs[index];
    post(@{
        @"comm": @{@"ct": @"24", @"cv": @"0", @"uin": @"0"},
        @"req": @{
            @"module": @"music.musichallSong.PlayLyricInfo",
            @"method": @"GetPlayLyricInfo",
            @"param": @{@"songID": song, @"crypt": @"1", @"qrc": @"1"},
        },
    }, ^(id root) {
        NSString *lyric = [root isKindOfClass:NSDictionary.class] ? dig(root, @[@"req", @"data", @"lyric"]) : nil;
        if (![lyric isKindOfClass:NSString.class]) lyric = [root isKindOfClass:NSDictionary.class] ? dig(root, @[@"req", @"lyric"]) : nil;
        NSString *text = [lyric isKindOfClass:NSString.class] ? hexDecoded(lyric) : nil;
        NSString *qrc = text.length ? qrcIn(text) : nil;
        NSArray<SGKaraokeLine *> *lines = qrc.length ? linesFromQRC(qrc) : nil;
        if (!lines.count && text.length) lines = linesFromLRC(text);
        if (lines.count) {
            SGLog(@"qqmusic: song %@ has %lu timed lines", song, (unsigned long)lines.count);
            done(lines);
        } else {
            tryLyrics(songs, index + 1, done);
        }
    });
}

SGLyricsAsk SGQQMusicAsk = ^(SGLyricsQuery *query, void (^done)(SGLyricsResult *result)) {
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
    NSString *lead = [artist componentsSeparatedByString:@" feat"].firstObject;
    post(@{
        @"comm": @{@"ct": @"19", @"cv": @"1859", @"uin": @"0"},
        @"req": @{
            @"module": @"music.search.SearchCgiService",
            @"method": @"DoSearchForQQMusicDesktop",
            @"param": @{
                @"search_type": @"0",
                @"grp": @"1",
                @"num_per_page": @"10",
                @"page_num": @"1",
                @"query": [NSString stringWithFormat:@"%@ %@", title, lead],
            },
        },
    }, ^(id root) {
        id list = dig(root, @[@"req", @"data", @"body", @"song", @"list"]);
        if (![list isKindOfClass:NSArray.class]) list = dig(root, @[@"req", @"data", @"song", @"list"]);
        NSMutableArray<NSDictionary *> *fitting = [NSMutableArray array];
        for (NSDictionary *song in [list isKindOfClass:NSArray.class] ? list : @[]) {
            if (![song isKindOfClass:NSDictionary.class]) continue;
            NSInteger length = SGLyricsIntIn(song[@"interval"]);
            if (seconds > 0 && length > 0 && labs(length - seconds) > kLengthSlack) continue;
            NSMutableString *credited = [NSMutableString string];
            id singers = song[@"singer"];
            for (NSDictionary *singer in [singers isKindOfClass:NSArray.class] ? singers : @[]) {
                if ([singer isKindOfClass:NSDictionary.class] && [singer[@"name"] isKindOfClass:NSString.class]) {
                    [credited appendFormat:@"%@ ", singer[@"name"]];
                }
            }
            NSString *name = credited.lowercaseString;
            NSString *wanted = lead.lowercaseString;
            if (name.length && wanted.length && ![name containsString:wanted] && ![wanted containsString:name]) continue;
            [fitting addObject:song];
        }
        [fitting sortUsingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
            return [@(labs(SGLyricsIntIn(a[@"interval"]) - seconds)) compare:@(labs(SGLyricsIntIn(b[@"interval"]) - seconds))];
        }];
        NSMutableArray<NSNumber *> *ids = [NSMutableArray array];
        for (NSDictionary *song in fitting) {
            id identifier = song[@"songid"] ?: song[@"songID"];
            if ([identifier respondsToSelector:@selector(integerValue)] && [identifier integerValue] && ids.count < kTriedSongs) {
                [ids addObject:@([identifier integerValue])];
            }
        }
        SGLog(@"qqmusic: %lu candidates for %@ by %@, trying %lu", (unsigned long)fitting.count, title, artist, (unsigned long)ids.count);
        tryLyrics(ids, 0, answer);
    });
};
