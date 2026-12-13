// What a track is, as the player reports it: the song's own details (title, artists, album, length,
// popularity), the musical ones Spotify sends along (tempo, key, mode), the analysis arrays a song map
// draws from (beats, downbeats, vocals, bands, sections) and the lists the info sheet shows (tags,
// credits, related songs, stories).
//
//     SGTrackInfo          the track's details
//     SGTrackInfoPerson    one credit: a name, a role, an artist or writer URI
//     SGTrackInfoRelated   a song around this one: a sample, a cover, an interpolation
//     SGTrackInfoStory     one story about the song: its text and where it came from
//     SGTrackInfoTag       a mood or genre word with a weight
//     SGTrackSection       one part of the song map: a name and a time range
//
// Chroma's SGTrackInfo is a plain model of 39 properties; its loader is not in the dylib's member list,
// so here it is filled from what the player already has (SPTPlayerTrack's metadata and SPTPlayerState),
// with no network loads: -readTrack:state: is the only filler, and it leaves a field nil, 0 or -1 when
// the player does not send it. `popularity` and `mode` use -1 for "not sent", which the sheet reads as
// unknown rather than as zero.
//
// Threading: main thread only, like the rest of Shared/Player.
#import <UIKit/UIKit.h>
#import "Headers/SPTPlayer.h"

@class SGTrackInfoPerson, SGTrackInfoRelated, SGTrackInfoStory, SGTrackInfoTag, SGTrackSection;

@interface SGTrackInfo : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic) BOOL loaded;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *versionTitle;
@property (nonatomic, copy) NSString *albumURI;
@property (nonatomic, copy) NSString *albumName;
@property (nonatomic, copy) NSArray<NSString *> *artists;
@property (nonatomic, copy) NSString *firstArtistURI;
@property (nonatomic, strong) NSURL *coverURL;
@property (nonatomic) BOOL explicitContent;
@property (nonatomic) NSInteger popularity;   // 0...100, -1 when the player does not send it
@property (nonatomic) NSInteger durationMs;
@property (nonatomic, strong) NSNumber *plays;
@property (nonatomic, copy) NSString *isrc;
@property (nonatomic, copy) NSString *language;
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *copyright;
@property (nonatomic, strong) NSDateComponents *released;
@property (nonatomic, copy) NSString *previewID;
@property (nonatomic) double bpm;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *camelot;
@property (nonatomic) NSInteger mode;         // 1 major, 0 minor, -1 when not sent
@property (nonatomic, strong) UIColor *camelotColor;
@property (nonatomic, copy) NSArray<NSNumber *> *beats;       // seconds
@property (nonatomic, strong) NSIndexSet *downbeats;          // indexes into beats
@property (nonatomic, copy) NSArray<NSNumber *> *vocals;      // one weight per vocalStep
@property (nonatomic) double vocalStart;
@property (nonatomic) double vocalStep;
@property (nonatomic, copy) NSArray<NSNumber *> *lows;        // one weight per waveStep
@property (nonatomic, copy) NSArray<NSNumber *> *mids;
@property (nonatomic, copy) NSArray<NSNumber *> *highs;
@property (nonatomic) double waveStep;
@property (nonatomic, copy) NSArray<SGTrackSection *> *sections;
@property (nonatomic, copy) NSArray<SGTrackInfoTag *> *tags;
@property (nonatomic, copy) NSArray<SGTrackInfoPerson *> *credits;
@property (nonatomic, copy) NSArray<SGTrackInfoRelated *> *related;
@property (nonatomic) BOOL songDNA;
@property (nonatomic, copy) NSArray<SGTrackInfoStory *> *stories;

// Reads `track` and `state` into the fields the player sends. Everything else is left empty or unknown.
- (void)readTrack:(SPTPlayerTrack *)track state:(SPTPlayerState *)state;
+ (instancetype)infoForTrack:(SPTPlayerTrack *)track state:(SPTPlayerState *)state;
// 0:00 for a time in seconds, for the map's ends and readouts.
+ (NSString *)clock:(double)seconds;
@end

@interface SGTrackInfoPerson : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *role;
@property (nonatomic, copy) NSString *group;
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, strong) NSURL *imageURL;
@property (nonatomic) BOOL ai;
@end

@interface SGTrackInfoRelated : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, strong) NSURL *imageURL;
@property (nonatomic) NSInteger year;
@property (nonatomic) NSInteger relation;
@property (nonatomic, copy) NSString *note;
@end

@interface SGTrackInfoStory : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSDictionary *links;
@property (nonatomic, copy) NSString *sourceName;
@property (nonatomic, strong) NSURL *sourceURL;
@end

@interface SGTrackInfoTag : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic) float weight;
@property (nonatomic) NSInteger type;
@end

@interface SGTrackSection : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic) double start;
@property (nonatomic) double duration;
+ (instancetype)name:(NSString *)name start:(double)start duration:(double)duration;
@end
