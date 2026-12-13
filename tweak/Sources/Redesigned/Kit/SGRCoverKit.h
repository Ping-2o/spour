// Covers, the redesign's: the media a cover is, the listing of them for an album, artist or
// playlist, the mosaic that draws several, and the sheet and editor that pick or crop one.
//
// Chroma's cover service reads and writes chroma.pw. Spour has no such backend, so everything here is
// the local half of that pipeline: files are read from disk, cropped on the phone and kept under
// Application Support/Spour/Covers, and the one place a server would be is marked "Server hook" in
// SGRCoverKit.m. SGRCoverListing and SGCoverMedia still parse the same JSON shape a server answers,
// so a service can be dropped in without changing the models.
//
// Threading: the models and the store are safe anywhere; the views, the sheet and the editor are main
// thread only.
#import <UIKit/UIKit.h>
#import <AVFoundation/AVFoundation.h>

// The cover switches and choices of Mod Settings > Covers & looks. They are read when the cover
// sheets open, so a change needs no restart.
#define SGRKeyCoverOwn @"spotifyglass.redesign.coverOwn"
#define SGRKeyCoverOwnShares @"spotifyglass.redesign.coverOwnShares"
#define SGRKeyCoverOwnRules @"spotifyglass.redesign.coverOwnRules"
#define SGRKeyCoverPicks @"spotifyglass.redesign.coverPicks"
#define SGRKeyCoverPickNames @"spotifyglass.redesign.coverPickNames"
#define SGRKeyCoverSwitches @"spotifyglass.redesign.coverSwitches"
#define SGRKeyCoverChoicesAccount @"spotifyglass.redesign.coverChoicesAccount"

BOOL SGRCoverOwnEnabled(void);
BOOL SGRCoverOwnSharesEnabled(void);

typedef NS_ENUM(NSInteger, SGCoverMediaKind) {
    SGCoverMediaStill,
    SGCoverMediaVideo,
};

// Why a file could not be read as a cover; 0 is fine.
typedef NS_ENUM(NSInteger, SGCoverRefusal) {
    SGCoverRefusalNone = 0,
    SGCoverRefusalMissing,
    SGCoverRefusalUnreadable,
    SGCoverRefusalUnsupported,
    SGCoverRefusalTooBig,
};

// One cover: a still or a video, where it is, and what the service knows about it. The properties are
// Chroma's, kept whole so the JSON of a listing round-trips.
@interface SGCoverMedia : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *spotifyID;
@property (nonatomic, copy) NSString *slot;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *reason;
@property (nonatomic, copy) NSString *color;
@property (nonatomic) NSInteger state;
@property (nonatomic) BOOL still;
@property (nonatomic) BOOL own;
@property (nonatomic) BOOL removalRequested;
@property (nonatomic) BOOL removalDeclined;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) NSURL *poster;
@property (nonatomic) NSInteger width;
@property (nonatomic) NSInteger height;
@property (nonatomic) NSInteger durationMs;
@property (nonatomic) NSInteger bytes;
@property (nonatomic) NSInteger picks;
+ (instancetype)fieldsFrom:(NSDictionary *)json;
+ (instancetype)uploadFrom:(NSDictionary *)json;
+ (instancetype)coverFrom:(NSDictionary *)json;
- (NSDictionary *)JSONObject;
@end

@interface SGCoverListing : NSObject
@property (nonatomic) BOOL community;
@property (nonatomic, copy) NSArray<SGCoverMedia *> *covers;
@property (nonatomic, copy) NSString *chosen;
+ (instancetype)listingFrom:(NSDictionary *)json;
- (SGCoverMedia *)coverWithID:(NSString *)identifier;
- (SGCoverMedia *)firstVideoFor:(NSString *)spotifyID fallbacks:(NSArray<SGCoverMedia *> *)fallbacks;
@end

// A cover file on disk being read in: what it is, how big and, for a video, how long.
@interface SGCoverSource : NSObject
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) NSData *data;
@property (nonatomic) SGCoverMediaKind kind;
@property (nonatomic) CGSize size;
@property (nonatomic) NSTimeInterval duration;
+ (instancetype)sourceAt:(NSURL *)url refusal:(SGCoverRefusal *)refusal;
@end

// The source a cover editor was opened on: the file, and what was read from it.
@interface SGOwnCoverSource : NSObject
@property (nonatomic, strong) NSURL *file;
@property (nonatomic) SGCoverMediaKind media;
@property (nonatomic) CGSize size;
@property (nonatomic) NSTimeInterval duration;
+ (instancetype)sourceAt:(NSURL *)url refusal:(SGCoverRefusal *)refusal;
+ (instancetype)read:(NSURL *)url refusal:(SGCoverRefusal *)refusal;
@end

// One round of the cover game: the song, the covers offered, which is right and the sharp copy.
@interface SGCoverRound : NSObject
@property (nonatomic, copy) NSString *song;
@property (nonatomic, copy) NSArray<NSString *> *choices;
@property (nonatomic) NSInteger right;
@property (nonatomic, strong) UIImage *sharp;
@property (nonatomic, copy) NSArray<NSNumber *> *levels;
@end

// Several covers laid over one another, the top one sharp, the ones under it blurred and dimmed.
@interface SGCoverMosaicView : UIView
- (void)showShadow:(BOOL)on;
- (void)place:(UIImage *)image nearest:(BOOL)nearest duration:(NSTimeInterval)duration;
- (void)dropBelow:(UIView *)view;
- (void)showLevel:(NSArray<NSNumber *> *)levels duration:(NSTimeInterval)duration;
- (void)showSharp:(UIImage *)image duration:(NSTimeInterval)duration;
- (void)clearWithDuration:(NSTimeInterval)duration;
- (void)setWaiting:(BOOL)waiting;
@end

// What a cover is being picked for: the page's item (a track, album, artist or playlist) and the
// still the page already shows.
@interface SGRCoverItem : NSObject
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *spotifyID;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *album;
@property (nonatomic, strong) UIImage *still;
@property (nonatomic, strong) id track;
@property (nonatomic, copy) NSString *trackID;
@property (nonatomic, copy) NSString *albumID;
@end

// How a page's colour reads: its ground, where the colour came from and a line about it.
@interface SGRCoverLook : NSObject
@property (nonatomic) NSInteger ground;
@property (nonatomic, strong) UIColor *source;
@property (nonatomic, strong) UIColor *pageColor;
@property (nonatomic, copy) NSString *summary;
@property (nonatomic, readonly) BOOL longDescent;
@end

// The colours a page draws with once its cover's colour is known.
@interface SGRCoverSource : NSObject
@property (nonatomic, strong) UIColor *color;
@property (nonatomic, copy) NSArray<UIColor *> *textColors;
@property (nonatomic) NSInteger ink;
@property (nonatomic) BOOL system;
+ (instancetype)sourceOfImage:(UIImage *)image;
+ (instancetype)sourceWithColor:(UIColor *)color;
+ (instancetype)sourceWithCatalog:(UIColor *)color;
@end

// A page's ink and fill colours, made from its cover.
@interface SGRCoverScheme : NSObject
@property (nonatomic, strong) UIColor *field;
@property (nonatomic, strong) UIColor *accent;
@property (nonatomic, strong) UIColor *accentOn;
@property (nonatomic, strong) UIColor *accentText;
@property (nonatomic, strong) UIColor *disc;
@property (nonatomic, strong) UIColor *discGlyph;
@property (nonatomic, strong) UIColor *ink;
@property (nonatomic, strong) UIColor *inkSecondary;
@property (nonatomic, strong) UIColor *inkTertiary;
@property (nonatomic, strong) UIColor *inkQuaternary;
@property (nonatomic, strong) UIColor *separator;
@property (nonatomic) BOOL light;
@property (nonatomic) BOOL accentPlay;
@property (nonatomic) BOOL schemePlay;
@property (nonatomic, readonly) BOOL whiteInk;
- (BOOL)playFill:(UIColor **)fill on:(UIColor **)on accentSwitch:(BOOL)accentSwitch;
+ (instancetype)schemeForPageColor:(UIColor *)pageColor themePage:(NSInteger)themePage source:(SGRCoverSource *)source foot:(UIColor *)foot vivid:(BOOL)vivid fullBleed:(BOOL)fullBleed;
+ (instancetype)schemeForPageColor:(UIColor *)pageColor themePage:(NSInteger)themePage source:(SGRCoverSource *)source ink:(NSInteger)ink textColors:(NSArray<UIColor *> *)textColors vivid:(BOOL)vivid hueShares:(NSArray<NSNumber *> *)hueShares fullBleed:(BOOL)fullBleed;
+ (instancetype)schemeForOwnField:(UIColor *)field page:(UIColor *)page;
@end

// The placeholder a cover sits in while it loads.
@interface SGRCoverStandIn : UIView
@property (nonatomic, strong) UIImage *picture;
@property (nonatomic, copy) NSString *track;
@property (nonatomic) NSUInteger waits;
@end

// The cover editor: the picture, a shape to crop it to, and for a video the start and length.
@interface SGRCoverEditor : UIViewController
- (instancetype)initWithSource:(SGOwnCoverSource *)source slot:(NSString *)slot done:(void (^)(SGCoverMedia *media))done;
@property (nonatomic, readonly) BOOL moving;
@property (nonatomic, readonly) NSString *label;
- (CGRect)crop;
@end

// The sheet of covers for an item: what the service has, what is on the phone, and a tile to add
// one of your own. Picking answers with the media chosen.
@interface SGRCoverSheet : UIViewController
- (instancetype)initWithItem:(SGRCoverItem *)item picked:(void (^)(SGCoverMedia *media))picked;
- (instancetype)initWithItem:(SGRCoverItem *)item picked:(void (^)(SGCoverMedia *media))picked chosen:(void (^)(SGCoverMedia *media))chosen trail:(NSString *)trail embedded:(BOOL)embedded;
@end

// Opens the picker for a cover slot: a photo or video from the library, then the editor on it.
// `slot` names where it goes ("album", "artist", "playlist"), and `done` gets the media, nil if the
// editor was left.
void SGROwnCoverAdd(UIViewController *host, NSString *slot, void (^done)(SGCoverMedia *media));
