#import "SGRecapParts.h"
#import "SGRecap.h"
#import "SGRecapPeriod.h"
#import "SGStatsItem.h"

@implementation SGRecapLine
@end

@implementation SGRecapMoment
@end

@implementation SGRecapStoryContext

- (NSString *)say:(NSString *)key {
    SGRecap *recap = self.recap;
    if ([key isEqualToString:@"title"]) return recap.period.name ?: @"Your recap";
    if ([key isEqualToString:@"time"]) return SGStatsDurationText(recap.ms, NO);
    if ([key isEqualToString:@"plays"]) return [NSString stringWithFormat:@"%lld plays", recap.plays];
    if ([key isEqualToString:@"topTrack"]) return recap.tracks.firstObject.title;
    if ([key isEqualToString:@"topArtist"]) return recap.artists.firstObject.title;
    if ([key isEqualToString:@"topAlbum"]) return recap.albums.firstObject.title;
    return nil;
}

@end

@implementation SGRecapTally
@end

@implementation SGRecapTrack
@end
