// Furigana over the redesign's lyrics (LyricsFurigana.h).
#import "LyricsFurigana.h"
#import "Shared/Lyrics/Lyrics.h"

NSArray<SGKaraokeRuby *> *SGRFuriganaForLine(SGKaraokeLine *line) {
    if (!line.words.count) return @[];
    NSString *text = SGKaraokeLineText(line);
    if (SGRomanizeLanguageOfText(text) != SGRomanizeLanguageJapanese) return @[];
    SGRomanizer *romanizer = [SGRomanizer new];
    NSArray<SGRomanized *> *romanized = [romanizer romanize:text language:SGRomanizeLanguageJapanese
        script:SGRomanizeScriptLatin];
    return SGKaraokeRubiesForLine(line, romanized);
}
