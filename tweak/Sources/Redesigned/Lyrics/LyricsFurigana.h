// Furigana over the redesign's lyrics: the reading above each word of a Japanese line, and the
// switch that shows it. The pronunciation switch and its key are the lyrics text's
// (LyricsText.h, SGRKeyLyricsPronunciation); this is the ruby line on top of it.
#import <Foundation/Foundation.h>
#import "Shared/Lyrics/LyricsRomanize.h"

@class SGKaraokeLine;

#define SGRKeyLyricsFurigana @"spotifyglass.redesign.lyricsFurigana"   // off until switched on

// The rubies of a line: each reading over the words it covers, timed by them. A line with no
// Japanese in it has none.
NSArray<SGKaraokeRuby *> *SGRFuriganaForLine(SGKaraokeLine *line);
