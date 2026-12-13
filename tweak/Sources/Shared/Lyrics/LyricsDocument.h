// A lyrics document, read and laid out: the lines a lyrics source brings (Shared/Lyrics/Lyrics.h),
// each split into the words of every part of it, a shader manifest's own description of how they are
// set, and the typesetter that turns one line into boxes of placed words. The rendering side of
// Chroma's pipeline (its Metal program and renderer) is the shader slice and is not here: this is the
// document, the manifest and the layout a view can draw from.
//
// Times are seconds from the start of the track, as the documents and manifests write them; the
// karaoke lines this converts from time in milliseconds.
#import <UIKit/UIKit.h>

@class SGKaraokeLine;

// The parts of a line, in the order a manifest may set them out. A box says which parts it holds as
// a bit each, so a view can pick a box's words apart.
typedef NS_ENUM(NSInteger, SGLyrPart) {
    SGLyrPartLyrics = 0,
    SGLyrPartPronunciation,
    SGLyrPartBacking,
    SGLyrPartBackingPronunciation,
    SGLyrPartTranslation,
    SGLyrPartCount,
};

// One word of one part: its text and when it is sung. `joined` is what the karaoke line's word says:
// nothing separates it from the word before, so the line lays it flush.
@interface SGLyrWord : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic) double start, end;
@property (nonatomic) BOOL joined;
+ (instancetype)wordWithText:(NSString *)text start:(double)start end:(double)end;
@end

// One line: its words, and the pronunciation, backing vocal and translation a source may give it.
// `estimated` says the times are a guess dressed up as timing; `isBreak` is the ♪ line between
// verses; `side` is the voice's side for a duet.
@interface SGLyrText : NSObject
@property (nonatomic, copy) NSArray<SGLyrWord *> *words;
@property (nonatomic, copy) NSArray<SGLyrWord *> *pronunciation;
@property (nonatomic, copy) NSArray<SGLyrWord *> *backing;
@property (nonatomic, copy) NSArray<SGLyrWord *> *backingPronunciation;
@property (nonatomic, copy) NSString *translation;
@property (nonatomic) double start, end;
@property (nonatomic) BOOL estimated, isBreak, side;
// The part's words, nil for a part the line has none of; the translation as one word.
- (NSArray<SGLyrWord *> *)wordsForPart:(SGLyrPart)part;
@end

// A manifest parameter, what a shader may expose: a number, a switch, a colour or a choice, with its
// range and the slot the renderer binds it to.
typedef NS_ENUM(NSInteger, SGLyrParamType) {
    SGLyrParamNumber = 0,
    SGLyrParamToggle,
    SGLyrParamColor,
    SGLyrParamChoice,
};

@interface SGLyrParam : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *label;
@property (nonatomic) SGLyrParamType type;
@property (nonatomic) double minimum, maximum, step;
@property (nonatomic, strong) id defaultValue;
@property (nonatomic) NSUInteger slot;
// The value as this parameter takes it: a number clamped to its range and snapped to its step, a
// switch as a bool, a colour or choice passed through.
- (id)fitted:(id)value;
+ (instancetype)paramWithJSON:(id)json;
@end

// A shader's description of how it draws lyrics: its name and summary, the font it asks for, how the
// lines are set, which parts it uses, and the parameters and images it binds. Chroma's manifests come
// from a lyrics shader's own files; here it also describes the redesign's karaoke look.
@interface SGLyrManifest : NSObject
@property (nonatomic, copy) NSString *name, *summary, *family;
@property (nonatomic) double fps, backgroundScale, weight, tracking, size, lineHeight, spacing, pad;
@property (nonatomic) BOOL italic, backgroundRequired, animated;
@property (nonatomic) NSInteger textCase;   // 0 as written, 1 upper, 2 lower
@property (nonatomic) NSInteger align;      // 0 leading, 1 centre, 2 trailing
@property (nonatomic) NSUInteger uses;      // a bit per SGLyrPart
@property (nonatomic, copy) NSArray<SGLyrParam *> *params;
@property (nonatomic, copy) NSArray *images;
// nil with `problem` filled for JSON that is not a manifest.
+ (instancetype)manifestWithJSON:(id)json problem:(NSString **)problem;
// JSON a manifest is written in, as an object: a dictionary, a JSON string or NSData.
+ (id)parse:(id)json problem:(NSString **)problem;
// Fills one slot id per parameter, and their values, for a renderer's bind: each parameter's default,
// since a shader's own stored values come with the shader slice.
- (void)slots:(NSUInteger *)slots values:(NSArray **)values;
@end

// One word placed in a box. The 5 doubles are its frame (x, y, width, height) and its advance; the
// 4 longs its start and end in milliseconds, the part it belongs to and its index in the box; the
// bool is `joined`.
typedef struct {
    double x, y, width, height, advance;
    long start, end, part, index;
    bool joined;
} SGLyrWordEntry;

// One row of words. The 5 doubles are its x, y, width, ascent and descent; the 3 longs its index, the
// index of its first word and how many words it holds.
typedef struct {
    double x, y, width, ascent, descent;
    long index, firstWord, wordCount;
} SGLyrRowEntry;

// A laid-out line: its words and rows, the height it takes, the ink it covers, the alignment it was
// laid at, which parts it holds and whether it is a break. Backed by growable data the typesetter
// fills; `words` and `rows` are pointers into it, valid until the next add.
@interface SGLyrBox : NSObject
@property (nonatomic, readonly) NSUInteger wordCount, rowCount;
@property (nonatomic, readonly) SGLyrWordEntry *words;
@property (nonatomic, readonly) SGLyrWordEntry *mutableWords;
@property (nonatomic, readonly) SGLyrRowEntry *rows;
@property (nonatomic, readonly) NSArray<NSString *> *texts;
@property (nonatomic, readonly) double height, inkX0, inkX1, align;
@property (nonatomic, readonly) NSUInteger parts;
@property (nonatomic, readonly) BOOL isBreak;
- (void)addWord:(SGLyrWordEntry)word text:(NSString *)text;
- (void)addRow:(SGLyrRowEntry)row;
// Called by the typesetter as it closes a row: the row's ink, and the box's running height.
- (void)growToHeight:(double)height;
@end

// Lays a line out at a width: measures each part with the manifest's font, wraps the words into rows
// and places them against the alignment. `em` is the largest text's point size, `backing` the scale of
// the backing vocal, `order` the SGLyrPart values in the order they are set out.
@interface SGLyrTypesetter : NSObject
@property (nonatomic, readonly) SGLyrManifest *manifest;
@property (nonatomic, readonly) double em, width, backing;
@property (nonatomic, readonly) NSArray<NSNumber *> *order;
@property (nonatomic, readonly) NSString *key;
@property (nonatomic, readonly) double breakHeight;
- (instancetype)initWithManifest:(SGLyrManifest *)manifest em:(double)em width:(double)width
                          order:(NSArray<NSNumber *> *)order backing:(double)backing;
// Chroma's initializer takes font files a shader ships; the mod has no such files, so the same
// signature without them builds with the system font the manifest's family names, if it is there.
- (UIFont *)fontOfSize:(double)size secondary:(BOOL)secondary;
- (NSString *)cased:(NSString *)text;
- (double)advance:(NSString *)text size:(double)size secondary:(BOOL)secondary;
// The scale a part is set at, relative to `em`.
- (double)shareOf:(SGLyrPart)part;
- (double)gapForSpacing:(double)spacing;
// Where a row sits in the width, 0 at the leading edge and 1 at the trailing one, mirrored for right
// to left.
- (double)rowAlignFor:(double)align rightToLeft:(BOOL)rightToLeft;
// Appends a part's words to the box, wrapping at the typesetter's width. `lineStart` and
// `untimedUntil` are when the line begins and when the untimed run of words ends, used to estimate a
// word the source did not time when `estimated`.
- (void)flow:(NSArray<SGLyrWord *> *)words part:(SGLyrPart)part lineStart:(double)lineStart
 untimedUntil:(double)untimedUntil into:(SGLyrBox *)box align:(double)align
 rightToLeft:(BOOL)rightToLeft estimated:(BOOL)estimated;
- (SGLyrBox *)boxFor:(SGLyrText *)text;
@end

// The existing karaoke lines as document lines: the words, pronunciation, backing vocal, its
// pronunciation and the translation (Shared/Lyrics/Lyrics.h), the times ms to seconds.
NSArray<SGLyrText *> *SGLyrTextsFromKaraokeLines(NSArray<SGKaraokeLine *> *lines);

// The manifest of the mod's own default lyrics shader: one centered line of bold text with a glow
// colour and a wave amount to adjust. A new object each call, since a caller may change it.
SGLyrManifest *SGLyrDefaultManifest(void);
