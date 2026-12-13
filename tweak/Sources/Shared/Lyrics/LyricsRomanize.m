// Romanization for lyrics (LyricsRomanize.h): Core Foundation's word tokenizer per language, its
// Latin transcription as the reading, and the binary's kana/Hangul/pinyin tables where the script
// asked for is Hangul. The tables themselves are in LyricsRomanTables.m.
#import "LyricsRomanize.h"
#import "Lyrics.h"
#import <CoreFoundation/CoreFoundation.h>

@implementation SGRomanized
@end

@implementation SGKaraokeRuby
@end

#pragma mark - the language

// Japanese kana, Chinese ideographs and Korean Hangul, as the scripts a line can be written in.
static BOOL HasKana(NSString *text) {
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if ((c >= 0x3040 && c <= 0x30FF) || (c >= 0xFF66 && c <= 0xFF9F)) return YES;
    }
    return NO;
}

static BOOL HasHangul(NSString *text) {
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c >= 0xAC00 && c <= 0xD7A3) return YES;
    }
    return NO;
}

static BOOL HasHan(NSString *text) {
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if ((c >= 0x3400 && c <= 0x4DBF) || (c >= 0x4E00 && c <= 0x9FFF)) return YES;
    }
    return NO;
}

SGRomanizeLanguage SGRomanizeLanguageOfText(NSString *text) {
    if (HasHangul(text)) return SGRomanizeLanguageKorean;
    if (HasKana(text)) return SGRomanizeLanguageJapanese;
    if (HasHan(text)) return SGRomanizeLanguageChinese;
    return SGRomanizeLanguageUnknown;
}

#pragma mark - the romanizer

@implementation SGRomanizer {
    CFStringTokenizerRef _japanese, _chinese;
    NSMutableDictionary<NSString *, NSString *> *_pinyin;
}

- (void)dealloc {
    if (_japanese) CFRelease(_japanese);
    if (_chinese) CFRelease(_chinese);
}

// One tokenizer over one string: a tokenizer only reads the string it was made with, so a new line
// replaces the one before.
- (CFStringTokenizerRef)tokenizerFor:(NSString *)text language:(SGRomanizeLanguage)language {
    CFLocaleRef locale = CFLocaleCreate(NULL, (__bridge CFStringRef)(language == SGRomanizeLanguageChinese ? @"zh" : @"ja"));
    CFStringTokenizerRef tokenizer = CFStringTokenizerCreate(NULL, (__bridge CFStringRef)text,
        CFRangeMake(0, (CFIndex)text.length), kCFStringTokenizerUnitWordBoundary, locale);
    CFRelease(locale);
    if (language == SGRomanizeLanguageChinese) {
        if (_chinese) CFRelease(_chinese);
        _chinese = tokenizer;
    } else {
        if (_japanese) CFRelease(_japanese);
        _japanese = tokenizer;
    }
    return tokenizer;
}

- (NSArray<SGRomanized *> *)romanize:(NSString *)text language:(SGRomanizeLanguage)language script:(SGRomanizeScript)script {
    if (!text.length) return @[];
    SGRomanizeLanguage reading = language;
    if (reading == SGRomanizeLanguageUnknown) reading = SGRomanizeLanguageOfText(text);
    NSMutableArray<SGRomanized *> *pieces = [NSMutableArray array];
    NSUInteger beforeEnd = 0;
    BOOL hasBefore = NO;

    if (reading == SGRomanizeLanguageKorean || reading == SGRomanizeLanguageUnknown) {
        // Korean, or a line in no CJK script: Hangul is read syllable by syllable and everything
        // else is already Latin or is kept as written.
        SGRomanized *piece = [SGRomanized new];
        piece.range = NSMakeRange(0, text.length);
        piece.text = text;
        piece.ruby = script == SGRomanizeScriptHangul ? text : SGRomajiForHangul(text);
        return @[piece];
    }

    CFStringTokenizerRef tokenizer = [self tokenizerFor:text language:reading];
    while (CFStringTokenizerAdvanceToNextToken(tokenizer) != kCFStringTokenizerTokenNone) {
        CFRange range = CFStringTokenizerGetCurrentTokenRange(tokenizer);
        if (range.location == kCFNotFound || range.length == 0) continue;
        NSString *token = [text substringWithRange:NSMakeRange((NSUInteger)range.location, (NSUInteger)range.length)];
        CFStringRef latin = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription);
        NSString *transcription = latin ? (__bridge_transfer NSString *)latin : nil;

        NSString *ruby;
        if (script == SGRomanizeScriptHangul) {
            if (reading == SGRomanizeLanguageJapanese) {
                // Kana becomes Hangul directly; a kanji has no kana in the token, so its Latin
                // reading is kept rather than guessed at.
                ruby = SGHangulForKana(token);
                if ([ruby isEqualToString:token] && transcription.length) ruby = transcription;
            } else {
                ruby = SGHangulForPinyin(transcription ?: token);
            }
        } else {
            if (transcription.length) ruby = transcription;
            else if (reading == SGRomanizeLanguageJapanese) ruby = SGRomajiForKana(token);
            else ruby = token;
        }

        SGRomanized *piece = [SGRomanized new];
        piece.range = NSMakeRange((NSUInteger)range.location, (NSUInteger)range.length);
        piece.text = token;
        piece.ruby = ruby.length ? ruby : token;
        piece.joined = hasBefore && beforeEnd == piece.range.location;
        [pieces addObject:piece];
        beforeEnd = NSMaxRange(piece.range);
        hasBefore = YES;
    }
    return pieces;
}

@end

#pragma mark - rubies

// Where each word of a line is in the line's own text, a space between the words that are not joined.
static NSArray<NSValue *> *WordRanges(SGKaraokeLine *line) {
    NSMutableArray<NSValue *> *ranges = [NSMutableArray array];
    NSUInteger at = 0;
    for (SGKaraokeWord *word in line.words) {
        if (at && !word.joined) at++;
        NSUInteger length = word.text.length;
        [ranges addObject:[NSValue valueWithRange:NSMakeRange(at, length)]];
        at += length;
    }
    return ranges;
}

NSArray<SGKaraokeRuby *> *SGKaraokeRubiesForLine(SGKaraokeLine *line, NSArray<SGRomanized *> *romanized) {
    NSArray<NSValue *> *ranges = WordRanges(line);
    NSMutableArray<SGKaraokeRuby *> *rubies = [NSMutableArray array];
    for (SGRomanized *piece in romanized) {
        NSRange range = piece.range;
        NSInteger first = -1, last = -1;
        for (NSUInteger i = 0; i < ranges.count; i++) {
            NSRange word = ranges[i].rangeValue;
            if (NSMaxRange(word) <= range.location || word.location >= NSMaxRange(range)) continue;
            if (first < 0) first = (NSInteger)i;
            last = (NSInteger)i;
        }
        if (first < 0) continue;   // a reading over no word: punctuation or a space
        SGKaraokeRuby *ruby = [SGKaraokeRuby new];
        ruby.reading = piece.ruby;
        ruby.firstWord = (NSUInteger)first;
        ruby.lastWord = (NSUInteger)last;
        ruby.firstChar = range.location - ranges[(NSUInteger)first].rangeValue.location;
        NSRange lastRange = ranges[(NSUInteger)last].rangeValue;
        NSUInteger end = MIN(NSMaxRange(range), NSMaxRange(lastRange));
        ruby.lastChar = end > lastRange.location ? end - lastRange.location : 0;
        ruby.start = line.words[(NSUInteger)first].start;
        ruby.end = line.words[(NSUInteger)last].end;
        [rubies addObject:ruby];
    }
    return rubies;
}
