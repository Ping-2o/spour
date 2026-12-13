#import "SGStatsTally.h"
#import "SGStatsPlay.h"

@implementation SGStatsTally

- (void)add:(SGStatsPlay *)play {
    self.read++;
    if (!play || play.discarded) {
        self.unreadable++;
        return;
    }
    if (play.written) {
        self.imported++;
        int64_t at = play.started * 1000;
        if (!self.first || at < self.first) self.first = at;
        if (at > self.last) self.last = at;
        return;
    }
    if (play.listenedMs < 30000) self.shorter++;
    else if (!play.title.length && !play.track.length) self.unnamed++;
    else self.already++;
}

@end
