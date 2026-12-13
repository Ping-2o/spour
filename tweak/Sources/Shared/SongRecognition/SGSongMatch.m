#import <QuartzCore/QuartzCore.h>
#import "SGSongMatch.h"

@implementation SGSongMatch

- (double)livePosition {
    // The match was made `offset` seconds into the song at `sampleStart` in the recording; the
    // recording and the song run at the same rate, so both clocks advance together.
    NSTimeInterval since = CACurrentMediaTime() - self.sampleStart;
    if (since < 0 || since > 3600) since = 0;   // a clock that is not the recording's: hold the match
    return self.offset + since;
}

@end
