// Romanization for lyrics: the Latin spelling of a line written in Japanese, Chinese or Korean, and
// the ruby readings a karaoke line carries over its words (Chroma's SGRomanizer, SGRomanized and
// SGKaraokeRuby). The kana and Hangul tables the binary ships are in LyricsRomanTables.m; the
// tokenizer is Core Foundation's, as Chroma's is.
//
// Threading: a romanizer is used on one thread at a time; the tables are built once, on first use.
#import <Foundation/Foundation.h>

@class SGKaraokeLine;

// Which language the line is written in. Unknown lets the romanizer read the script itself.
typedef NS_ENUM(NSInteger, SGRomanizeLanguage) {
    SGRomanizeLanguageUnknown = 0,
    SGRomanizeLanguageJapanese,
    SGRomanizeLanguageChinese,
    SGRomanizeLanguageKorean,
};

// How the reading is written: in the Latin alphabet (Apple Music's pronunciation), or in Hangul
// where the user asked for Korean letters over Japanese or Chinese.
typedef NS_ENUM(NSInteger, SGRomanizeScript) {
    SGRomanizeScriptLatin = 0,
    SGRomanizeScriptHangul,
};

// One piece of a line and the reading above it: `text` is the piece as written, `ruby` how it sounds,
// `range` where it is in the line (UTF-16), and `joined` that nothing separates it from the piece
// before it.
@interface SGRomanized : NSObject
@property (nonatomic) NSRange range;
@property (nonatomic, copy) NSString *text;
@property (nonatomic) BOOL joined;
@property (nonatomic, copy) NSString *ruby;
@end

// A reading over a run of a karaoke line: the words and characters it starts and ends at, its times
// in milliseconds, and the reading itself.
@interface SGKaraokeRuby : NSObject
@property (nonatomic, copy) NSString *reading;
@property (nonatomic) NSUInteger firstWord, firstChar, lastWord, lastChar;
@property (nonatomic) NSInteger start, end;
@end

@interface SGRomanizer : NSObject
// The line split into pieces, each with its reading in `script`. A line already in the Latin
// alphabet comes back as one piece with itself as its reading.
- (NSArray<SGRomanized *> *)romanize:(NSString *)text language:(SGRomanizeLanguage)language script:(SGRomanizeScript)script;
@end

// The language a text is written in, from the scripts it uses; Unknown for a text with no Japanese,
// Chinese or Korean in it.
SGRomanizeLanguage SGRomanizeLanguageOfText(NSString *text);

// The kana/katakana in `text` as romaji, and as Hangul; characters with no entry are kept.
NSString *SGRomajiForKana(NSString *text);
NSString *SGHangulForKana(NSString *text);
// A pinyin syllable in Hangul, as the binary's table spells it.
NSString *SGHangulForPinyin(NSString *pinyin);
// Hangul as Revised Romanization.
NSString *SGRomajiForHangul(NSString *text);

// The rubies of a line for readings over it: each reading's words and times come from the karaoke
// words its range falls in.
NSArray<SGKaraokeRuby *> *SGKaraokeRubiesForLine(SGKaraokeLine *line, NSArray<SGRomanized *> *romanized);
