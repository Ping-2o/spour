#import "SGQueue.h"

static NSString *SGQueueStringOf(id uri) {
    if ([uri isKindOfClass:NSString.class]) return uri;
    if ([uri isKindOfClass:NSURL.class]) return ((NSURL *)uri).absoluteString;
    return nil;
}

@implementation SGQueueItem
+ (instancetype)itemWithTrack:(SPTPlayerTrack *)track {
    if (!track) return nil;
    SGQueueItem *item = [self new];
    item->_track = track;
    item->_title = track.trackTitle.length ? track.trackTitle : @"Unknown track";
    item->_artist = track.artistName.length ? track.artistName : @"";
    item->_uri = SGQueueStringOf(track.URI);
    NSDictionary<NSString *, NSString *> *metadata = track.metadata;
    id album = metadata[@"album_title"], length = metadata[@"duration"];
    if ([album isKindOfClass:NSString.class]) item->_album = album;
    if ([length respondsToSelector:@selector(doubleValue)]) item->_durationMs = [length doubleValue];
    return item;
}
@end

@implementation SGQueueSnapshot
+ (instancetype)snapshotWithState:(SPTPlayerState *)state {
    if (!state) return nil;
    SGQueueSnapshot *snapshot = [self new];
    snapshot->_current = [SGQueueItem itemWithTrack:state.track];
    NSMutableArray *history = [NSMutableArray array], *next = [NSMutableArray array];
    for (SPTPlayerTrack *track in state.reverse) {
        SGQueueItem *item = [SGQueueItem itemWithTrack:track];
        if (item) [history addObject:item];
    }
    for (SPTPlayerTrack *track in state.future) {
        SGQueueItem *item = [SGQueueItem itemWithTrack:track];
        if (item) [next addObject:item];
    }
    snapshot->_history = history;
    snapshot->_next = next;
    SPTPlayerOptions *options = [state respondsToSelector:@selector(options)] ? state.options : nil;
    snapshot->_shuffle = [options respondsToSelector:@selector(shufflingContext)] && options.shufflingContext;
    if ([options respondsToSelector:@selector(repeatingTrack)] && options.repeatingTrack) snapshot->_repeatMode = 2;
    else if ([options respondsToSelector:@selector(repeatingContext)] && options.repeatingContext) snapshot->_repeatMode = 1;
    return snapshot;
}

static BOOL sameItems(NSArray<SGQueueItem *> *a, NSArray<SGQueueItem *> *b) {
    if (a.count != b.count) return NO;
    for (NSUInteger i = 0; i < a.count; i++) {
        if (![a[i].uri isEqualToString:b[i].uri]) return NO;
    }
    return YES;
}

- (BOOL)isEqualToList:(SGQueueSnapshot *)other {
    if (other == self) return YES;
    if (!other) return NO;
    if (self.shuffle != other.shuffle || self.repeatMode != other.repeatMode) return NO;
    if (![self.current.uri isEqualToString:other.current.uri]) return NO;
    return sameItems(self.history, other.history) && sameItems(self.next, other.next);
}
@end
