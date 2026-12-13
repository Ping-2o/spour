// A song as the shader walks it: one entry per line and per break, each with the timing the sweep and
// the focus need, and the maps that find an entry by its place. An entry also remembers the box and
// textures last built for it, so a frame that did not change is not measured again.
#import <UIKit/UIKit.h>
#import "Lyrics.h"

@class SGLyrBox, SGLyrTextures, SGLyricsShaderSong;

// When a line is sung: its own span, where the sweep ends (a backing vocal may run on), the
// neighbours' edges, and its place in the song. Seconds.
typedef struct {
    double start, end, sungEnd, nextStart, prevEnd;
    double index, kind, seed, side;
} SGLyrTiming;

// Where a line was last put: the line itself, whether it is a break, its top, how large it was drawn,
// how far it is from the line in focus and how faded it is.
typedef struct {
    __unsafe_unretained SGKaraokeLine *line;
    BOOL isBreak;
    double top, scale, distance, fade;
} SGLyrPlacement;

@interface SGLyricsShaderEntry : NSObject
@property (nonatomic) SGLyrTiming timing;
@property (nonatomic) float opacity, singing, presence;
@property (nonatomic) CGRect lastRect;
@property (nonatomic) double lastDistance, lastFade;
@property (nonatomic) SGLyrPlacement lastPlacement;
@property (nonatomic) NSUInteger placedAt, drawnAt, wantedAt, usedAt, boxSerial, texturesSerial;
@property (nonatomic) double texturesTpp;
@property (nonatomic) BOOL isBreak, building;
@property (nonatomic) NSInteger index, lineIndex;
@property (nonatomic, strong) SGKaraokeLine *line;
@property (nonatomic, strong) SGLyricsShaderSong *song;
@property (nonatomic, strong) SGLyrBox *box;
@property (nonatomic, strong) SGLyrTextures *textures;
@end

@interface SGLyricsShaderSong : NSObject
@property (nonatomic, copy) NSArray<SGLyricsShaderEntry *> *entries;   // in display order
@property (nonatomic, strong) NSMapTable<NSNumber *, SGLyricsShaderEntry *> *lines, *breaks;
@property (nonatomic, copy) NSString *uri;
@property (nonatomic) BOOL wordsTimed;
@property (nonatomic, copy) NSArray<SGKaraokeLine *> *source;
- (instancetype)initWithLines:(NSArray<SGKaraokeLine *> *)lines track:(id)track;
// The entry for a line index, or for a break index (breaks counted apart from lines).
- (SGLyricsShaderEntry *)entryFor:(NSInteger)index isBreak:(BOOL)isBreak;
@end
