// The meaning and credit matches and the spelt line (LyricsMatch.h).
#import "LyricsMatch.h"
#import "Lyrics.h"
#import "LyricsRomanize.h"
#import <objc/runtime.h>

@implementation SGMatchLine
@end

@implementation SGMeaningsMatch
@end

#pragma mark - the spelt line

// The words of a reading as a karaoke line: one word per ruby, timed by the words it covers. A
// reading over an unspaced script stays flush; a reading of a spaced one is a word of its own.
static SGKaraokeLine *SpokenLine(SGKaraokeLine *line, NSArray<SGKaraokeRuby *> *rubies, BOOL unspaced) {
    if (!line || !rubies.count) return nil;
    SGKaraokeLine *spoken = [SGKaraokeLine new];
    NSMutableArray<SGKaraokeWord *> *words = [NSMutableArray array];
    for (SGKaraokeRuby *ruby in rubies) {
        SGKaraokeWord *word = [SGKaraokeWord new];
        word.text = ruby.reading;
        word.start = ruby.start;
        word.end = ruby.end;
        word.joined = unspaced || words.count == 0;
        [words addObject:word];
    }
    spoken.words = words;
    spoken.start = line.start;
    spoken.end = line.end;
    spoken.timing = line.timing;
    return spoken;
}

@implementation SGLyricsSpelt

+ (instancetype)speltForLine:(SGKaraokeLine *)line script:(NSInteger)script {
    if (!line) return nil;
    SGRomanizeScript shown = script == SGRomanizeScriptHangul ? SGRomanizeScriptHangul : SGRomanizeScriptLatin;
    SGRomanizer *romanizer = [SGRomanizer new];
    NSString *text = SGKaraokeLineText(line);
    NSArray<SGRomanized *> *romanized = [romanizer romanize:text language:SGRomanizeLanguageUnknown script:shown];
    NSArray<SGKaraokeRuby *> *rubies = SGKaraokeRubiesForLine(line, romanized);
    BOOL unspaced = SGKaraokeUnspacedScript(text);

    SGLyricsSpelt *spelt = [SGLyricsSpelt new];
    spelt.pronunciation = SpokenLine(line, rubies, unspaced);
    if (line.backing) {
        NSArray<SGRomanized *> *backing = [romanizer romanize:SGKaraokeLineText(line.backing)
            language:SGRomanizeLanguageUnknown script:shown];
        spelt.backingPronunciation = SpokenLine(line.backing, SGKaraokeRubiesForLine(line.backing, backing), unspaced);
    }
    spelt.furigana = rubies;
    spelt.hangul = shown == SGRomanizeScriptHangul;
    return spelt;
}

@end

#pragma mark - the credit

@implementation SGLyricsCredit
@end

static const void *kCreditKey = &kCreditKey;

void SGLyricsCreditAttach(UIView *view, SGLyricsCredit *credit) {
    if (!view || !credit) return;
    objc_setAssociatedObject(view, kCreditKey, credit, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:[SGLyricsCreditTap shared]
        action:@selector(tapped:)];
    tap.delegate = [SGLyricsCreditTap shared];
    [view addGestureRecognizer:tap];
    view.userInteractionEnabled = YES;
}

@implementation SGLyricsCreditTap

+ (instancetype)shared {
    static SGLyricsCreditTap *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGLyricsCreditTap new]; });
    return shared;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)recognizer {
    SGLyricsCredit *credit = objc_getAssociatedObject(recognizer.view, kCreditKey);
    return credit.links.count > 0;
}

- (void)tapped:(UITapGestureRecognizer *)tap {
    SGLyricsCredit *credit = objc_getAssociatedObject(tap.view, kCreditKey);
    NSURL *link = credit.links.firstObject;
    if (!link) return;
    [UIApplication.sharedApplication openURL:link options:@{} completionHandler:nil];
}

@end
