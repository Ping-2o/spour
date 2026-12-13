// A song's lyric lines for the lyric game, through the same sources the Lyrics page uses. Only the
// text and the line's times are kept: the game hides a word, it does not sweep one.
#import "Shared/Games/SGGames.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LyricsSources/LyricsSources.h"

void SGGameFetchLyricLines(SGGameSong *song, void (^done)(NSArray<SGGameLyricLine *> *lines)) {
    NSString *trackID = song.trackID;
    if (!trackID.length) {
        if (done) done(nil);
        return;
    }
    SGLyricsFetch(trackID, ^(SGLyricsResult *result) {
        NSMutableArray<SGGameLyricLine *> *lines = [NSMutableArray array];
        for (SGKaraokeLine *line in result.karaokeLines) {
            NSString *text = SGKaraokeLineText(line);
            text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            if (!text.length || [text isEqualToString:@"♪"]) continue;
            SGGameLyricLine *kept = [SGGameLyricLine new];
            kept.text = text;
            kept.start = line.start;
            kept.end = SGKaraokeSungEnd(line);
            [lines addObject:kept];
        }
        if (done) done(lines.count >= 2 ? lines : nil);
    });
}
