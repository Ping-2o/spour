#import "SGTrackInfo.h"
#import "PlayerState.h"

static NSString *SGTrackString(NSDictionary *metadata, NSString *key) {
    id value = metadata[key];
    if ([value isKindOfClass:NSString.class]) return value;
    if ([value respondsToSelector:@selector(stringValue)]) return [value stringValue];
    return nil;
}

static double SGTrackDouble(NSDictionary *metadata, NSString *key) {
    id value = metadata[key];
    return [value respondsToSelector:@selector(doubleValue)] ? [value doubleValue] : 0;
}

// The Camelot wheel's twelve colours, one per number: the key's number picks the hue.
static UIColor *SGTrackCamelotColor(NSString *camelot) {
    if (!camelot.length) return nil;
    NSInteger number = camelot.integerValue;
    if (number < 1 || number > 12) return nil;
    return [UIColor colorWithHue:(number - 1) / 12.0 saturation:0.72 brightness:0.92 alpha:1];
}

@implementation SGTrackInfo

- (instancetype)init {
    self = [super init];
    if (!self) return nil;
    _popularity = -1;
    _mode = -1;
    _beats = @[];
    _vocals = @[];
    _lows = @[];
    _mids = @[];
    _highs = @[];
    _sections = @[];
    _tags = @[];
    _credits = @[];
    _related = @[];
    _stories = @[];
    return self;
}

+ (NSString *)clock:(double)seconds {
    NSInteger total = (NSInteger)MAX(0, seconds);
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(total / 60), (long)(total % 60)];
}

- (void)readTrack:(SPTPlayerTrack *)track state:(SPTPlayerState *)state {
    if (!track) return;
    NSDictionary<NSString *, NSString *> *metadata = track.metadata;
    _uri = SGURIString(track.URI);
    _title = track.trackTitle;
    _versionTitle = SGTrackString(metadata, @"version_title");
    _albumURI = SGTrackString(metadata, @"album_uri");
    _albumName = SGTrackString(metadata, @"album_title");
    _firstArtistURI = SGTrackString(metadata, @"artist_uri");

    NSMutableArray<NSString *> *artists = [NSMutableArray array];
    NSMutableArray<SGTrackInfoPerson *> *credits = [NSMutableArray array];
    NSString *first = SGTrackString(metadata, @"artist_name") ?: track.artistName;
    if (first.length) {
        [artists addObject:first];
        SGTrackInfoPerson *person = [SGTrackInfoPerson new];
        person.name = first;
        person.role = @"Artist";
        person.uri = _firstArtistURI;
        [credits addObject:person];
    }
    for (NSUInteger index = 1; index < 32; index++) {
        NSString *name = SGTrackString(metadata, [NSString stringWithFormat:@"artist_name:%lu", (unsigned long)index]);
        if (!name.length) break;
        [artists addObject:name];
        SGTrackInfoPerson *person = [SGTrackInfoPerson new];
        person.name = name;
        person.role = @"Artist";
        person.uri = SGTrackString(metadata, [NSString stringWithFormat:@"artist_uri:%lu", (unsigned long)index]);
        [credits addObject:person];
    }
    _artists = artists;
    _credits = credits;

    NSString *image = SGTrackString(metadata, @"image_url");
    if ([image hasPrefix:@"http"]) _coverURL = [NSURL URLWithString:image];

    id duration = metadata[@"duration"];
    _durationMs = [duration respondsToSelector:@selector(longLongValue)] ? [duration longLongValue] : (NSInteger)(state.duration * 1000);
    _explicitContent = [metadata[@"explicit"] respondsToSelector:@selector(boolValue)] && [metadata[@"explicit"] boolValue];
    id popularity = metadata[@"popularity"];
    _popularity = [popularity respondsToSelector:@selector(integerValue)] ? [popularity integerValue] : -1;
    id plays = metadata[@"plays"];
    _plays = [plays isKindOfClass:NSNumber.class] ? plays : nil;

    _isrc = SGTrackString(metadata, @"isrc");
    _language = SGTrackString(metadata, @"language");
    _label = SGTrackString(metadata, @"label");
    _copyright = SGTrackString(metadata, @"copyright");
    _previewID = SGTrackString(metadata, @"preview_id");

    _bpm = SGTrackDouble(metadata, @"bpm");
    _key = SGTrackString(metadata, @"key");
    _camelot = SGTrackString(metadata, @"camelot");
    _camelotColor = SGTrackCamelotColor(_camelot);
    id mode = metadata[@"mode"];
    _mode = [mode respondsToSelector:@selector(integerValue)] ? [mode integerValue] : -1;

    NSString *released = SGTrackString(metadata, @"release_date");
    if (released.length >= 10) {
        NSArray<NSString *> *parts = [released componentsSeparatedByString:@"-"];
        if (parts.count >= 3) {
            NSDateComponents *components = [NSDateComponents new];
            components.year = parts[0].integerValue;
            components.month = parts[1].integerValue;
            components.day = parts[2].integerValue;
            _released = components;
        }
    }

    _loaded = YES;
}

+ (instancetype)infoForTrack:(SPTPlayerTrack *)track state:(SPTPlayerState *)state {
    SGTrackInfo *info = [self new];
    [info readTrack:track state:state];
    return info;
}

@end

@implementation SGTrackInfoPerson
@end

@implementation SGTrackInfoRelated
@end

@implementation SGTrackInfoStory
@end

@implementation SGTrackInfoTag
@end

@implementation SGTrackSection
+ (instancetype)name:(NSString *)name start:(double)start duration:(double)duration {
    SGTrackSection *section = [self new];
    section.name = name;
    section.start = start;
    section.duration = duration;
    return section;
}
@end
