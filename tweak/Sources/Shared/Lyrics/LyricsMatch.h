// The lines a meaning or a credit is matched to, and the line spelt out: Chroma's SGMatchLine,
// SGMeaningsMatch, SGLyricsSpelt, SGLyricsCredit and SGLyricsCreditTap. A match pairs a line of the
// lyrics with the words a meaning or a rhyme was found on; a spelt line is the karaoke line again
// with its pronunciation, its backing's pronunciation and its ruby readings.
//
// Threading: main thread; SGLyricsCreditTap opens links on it.
#import <UIKit/UIKit.h>

@class SGKaraokeLine;

// The keys the pronunciation is shown under: whether to show it at all, and the script it is shown
// in (SGRomanizeScript in LyricsRomanize.h, stored as its index).
#define SGKeyLyricsPronunciation @"spotifyglass.lyricsPronunciation"
#define SGKeyLyricsPronunciationScript @"spotifyglass.lyricsPronunciationScript"

// A line of the lyrics and the words of it a meaning or a rhyme was found on.
@interface SGMatchLine : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSArray<NSString *> *words;
@end

// The lines a meaning's fragments fall on, and the fragment index for each of them.
@interface SGMeaningsMatch : NSObject
@property (nonatomic, copy) NSArray<SGMatchLine *> *lines;
@property (nonatomic, copy) NSDictionary<NSNumber *, NSArray<NSNumber *> *> *byLine;
@end

// A line spelt out: the line's pronunciation and its backing's, the ruby readings over its words,
// and whether those readings are Hangul rather than Latin.
@interface SGLyricsSpelt : NSObject
@property (nonatomic, strong) SGKaraokeLine *pronunciation;
@property (nonatomic, strong) SGKaraokeLine *backingPronunciation;
@property (nonatomic, copy) NSArray *furigana;
@property (nonatomic) BOOL hangul;
// The line spelt in `script`: each reading over the words it covers, timed by them.
+ (instancetype)speltForLine:(SGKaraokeLine *)line script:(NSInteger)script;
@end

// Who the lyrics came from: the line to show, the titles of the links in it and the links
// themselves, and whether a source is required to be named.
@interface SGLyricsCredit : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSArray<NSString *> *linkTitles;
@property (nonatomic, copy) NSArray<NSURL *> *links;
@property (nonatomic) BOOL required;
@end

// The one tap recognizer a credit's links are opened with: a tap on the label opens its first link.
@interface SGLyricsCreditTap : NSObject <UIGestureRecognizerDelegate>
+ (instancetype)shared;
- (void)tapped:(UITapGestureRecognizer *)tap;
@end

// Puts a tap recognizer on `view` that opens `credit`'s links, and keeps the credit for it.
void SGLyricsCreditAttach(UIView *view, SGLyricsCredit *credit);
