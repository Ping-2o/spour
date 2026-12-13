// Looks, the redesign's: a look is a picture, a logo and a shader kept together, and the list of them
// is what the look sheet shows for an album, artist or playlist.
//
// Chroma's looks come from chroma.pw. Spour has no such backend, so SGRLookService is the local
// pipeline: it reads and writes JSON under Application Support/Spour/Looks, and the one function that
// would talk to a server is marked "Server hook" in SGRLookKit.m. A build with a service sets a
// handler with SGRSetLookServiceHandler() and the same models carry its answers.
//
// Threading: the models and the store are safe anywhere; the tiles, previews, sheet and editor are
// main thread only.
#import <UIKit/UIKit.h>

#define SGRKeyLookCustom @"spotifyglass.redesign.lookCustom"
#define SGRKeyLookOwnShares @"spotifyglass.redesign.lookOwnShares"
#define SGRKeyLookPicks @"spotifyglass.redesign.lookPicks"
#define SGRKeyLookSwitches @"spotifyglass.redesign.lookSwitches"
#define SGRKeyLookChoicesAccount @"spotifyglass.redesign.lookChoicesAccount"

// Posted when a look is saved, picked or removed; the name is Chroma's, without ".redesign.".
extern NSNotificationName const SGRLooksChangedNotification;

BOOL SGRLookCustomEnabled(void);
BOOL SGRLookOwnSharesEnabled(void);

@class SGRLookResolution, SGLook;

@interface SGLookPicture : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *contentHash;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) NSURL *poster;
@property (nonatomic) BOOL video;
@property (nonatomic) CGSize size;
@property (nonatomic) NSInteger durationMs;
@property (nonatomic) NSInteger bytes;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic) CGPoint focus;
@end

@interface SGLookShader : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *contentHash;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *presetID;
@property (nonatomic) NSInteger presetVersion;
@property (nonatomic, copy) NSArray *uses;
@end

@interface SGLookLogo : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic) CGSize pixels;
@property (nonatomic) BOOL animated;
@property (nonatomic) BOOL background;
@property (nonatomic) BOOL dark;
@property (nonatomic) CGFloat size;
@property (nonatomic) CGPoint offset;
@property (nonatomic, strong) SGLookShader *shader;
@end

@interface SGLook : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *versionID;
@property (nonatomic) NSInteger version;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *spotifyID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *authorName;
@property (nonatomic) BOOL byChroma;
@property (nonatomic) BOOL own;
@property (nonatomic) NSInteger hearts;
@property (nonatomic) BOOL hearted;
@property (nonatomic, strong) SGLookPicture *picture;
@property (nonatomic, strong) SGLookLogo *logo;
@property (nonatomic) BOOL logoHidden;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, strong) UIColor *keyColor;
@property (nonatomic, strong) NSURL *preview;
@property (nonatomic, strong) NSDate *publishedAt;
@property (nonatomic, strong) NSDate *updatedAt;
@property (nonatomic, copy) NSString *state;
@property (nonatomic, copy) NSString *note;
@property (nonatomic, strong) SGLook *pending;
@property (nonatomic, copy) NSArray<SGLook *> *versions;
@property (nonatomic, copy) NSDictionary *json;
- (SGLook *)lookWithHearts:(NSInteger)hearts hearted:(BOOL)hearted;
- (NSDictionary *)JSONObject;
+ (instancetype)lookFromJSON:(NSDictionary *)json;
@end

@interface SGLookList : NSObject
@property (nonatomic, strong) SGLook *best;
@property (nonatomic, copy) NSArray<SGLook *> *looks;
@property (nonatomic, copy) NSString *chosen;
@property (nonatomic, strong) NSDate *fetched;
@property (nonatomic, copy) NSString *account;
@property (nonatomic, copy) NSString *etag;
@property (nonatomic, copy) NSDictionary *body;
@property (nonatomic) BOOL stub;
- (SGLook *)lookWithIdentifier:(NSString *)identifier;
@end

@interface SGLookDraft : NSObject
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *spotifyID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *replaces;
@property (nonatomic, strong) NSDictionary *picture;
@property (nonatomic, strong) NSDictionary *logo;
@property (nonatomic, strong) NSURL *pictureFile;
@property (nonatomic, strong) NSURL *logoFile;
@property (nonatomic, strong) NSDictionary *shader;
@property (nonatomic) CGPoint focus;
@property (nonatomic) CGFloat logoSize;
@property (nonatomic) CGPoint logoOffset;
@property (nonatomic, copy) NSString *key;
@end

@interface SGLookCustomExtras : NSObject
@property (nonatomic, copy) NSString *from;
@property (nonatomic) CGPoint focus;
@property (nonatomic) CGFloat logoSize;
@property (nonatomic) CGPoint logoOffset;
@property (nonatomic, copy) NSString *key;
@property (nonatomic, strong) UIColor *keyColor;
@property (nonatomic, strong) NSDictionary *logo;
@property (nonatomic) BOOL logoHidden;
@property (nonatomic, strong) NSDictionary *shader;
@property (nonatomic, strong) NSDictionary *record;
@end

// Why a look was refused: held by the service's rules, not by the phone.
@interface SGLookRefusal : NSObject
@property (nonatomic) NSInteger status;
@property (nonatomic, copy) NSString *code;
@property (nonatomic, copy) NSString *message;
@property (nonatomic) NSInteger piece;
@property (nonatomic, copy) NSString *pieceCode;
@property (nonatomic, copy) NSString *origin;
@property (nonatomic, copy) NSArray *diagnostics;
@property (nonatomic, copy) NSString *rules;
@property (nonatomic) NSInteger rulesVersion;
@property (nonatomic) NSTimeInterval retryAfter;
@end

// What drawing a look comes down to: the look, the custom extras over it, the logo and its size,
// focus and offset. Two resolutions with the same signature draw the same thing.
@interface SGRLookResolution : NSObject
@property (nonatomic) NSInteger mode;
@property (nonatomic, strong) SGLook *look;
@property (nonatomic, strong) SGLookCustomExtras *custom;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *spotifyID;
@property (nonatomic, strong) SGLookLogo *logo;
@property (nonatomic) BOOL logoHidden;
@property (nonatomic) CGPoint focus;
@property (nonatomic) CGFloat logoSize;
@property (nonatomic) CGPoint logoOffset;
@property (nonatomic, strong) UIColor *keyColor;
@property (nonatomic, readonly) NSString *signature;
- (BOOL)drawsLike:(SGRLookResolution *)other;
@end

// One resolved look pinned for a page, and the objects told when it changes.
@interface SGRLookPin : NSObject
@property (nonatomic, copy) NSString *item;
@property (nonatomic, copy) NSString *inputs;
@property (nonatomic, strong) SGRLookResolution *resolution;
@property (nonatomic, strong) SGRLookResolution *notified;
@property (nonatomic, copy) void (^changed)(void);
@property (nonatomic, copy) NSArray *observers;
@property (nonatomic) NSUInteger generation;
@property (nonatomic) NSTimeInterval at;
@end

// Drives the shader previews in a scroll view, one step a frame while they are on screen.
@interface SGRLookPreviews : NSObject
- (instancetype)initWithScroll:(UIScrollView *)scroll;
- (void)setCards:(NSArray *)cards;
- (void)stop;
- (void)update;
@end

// A look in the strip: its card, name, hearts and the buttons over it.
@interface SGRLookTile : UIControl
@property (nonatomic, readonly) UIView *card;
@property (nonatomic, strong) SGLook *look;
@property (nonatomic) BOOL chosen;
@property (nonatomic, copy) void (^heart)(void);
@property (nonatomic, copy) void (^make)(void);
@property (nonatomic, copy) void (^edit)(void);
- (instancetype)initCustom:(BOOL)custom;
- (void)setEdit:(void (^)(void))edit;
- (void)showHearts:(NSInteger)hearts hearted:(BOOL)hearted;
+ (NSString *)editTitle;
@end

// What the look sheet is for: the item and the page it is drawn on.
@interface SGRLookSheetItem : NSObject
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *spotifyID;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *appleArtist;
@property (nonatomic, strong) id cover;
@property (nonatomic, copy) NSURL *(^currentLogo)(void);
@property (nonatomic, strong) UIView *page;
@property (nonatomic, strong) UIView *titleView;
@property (nonatomic) BOOL noLogos;
@property (nonatomic, strong) UIImage *shownPicture;
@property (nonatomic, strong) UIImage *shownLogo;
@property (nonatomic, copy) void (^pictureChanged)(void);
@property (nonatomic, copy) void (^logoChanged)(void);
@property (nonatomic, copy) NSDictionary *(^makeLook)(void);
@property (nonatomic, strong) UIView *header;
@property (nonatomic, copy) void (^place)(void);
@property (nonatomic, copy) UIImage *(^currentPicture)(void);
@property (nonatomic, copy) NSString *artist;
@end

// The sheet: the looks for an item, a segment per kind, and the strip of their previews.
@interface SGRLookSheet : UIViewController
- (instancetype)initWithItem:(SGRLookSheetItem *)item segment:(NSInteger)segment;
@end

// The editor: the look's picture with its logo over it, the size and place of the logo, its colour
// and shader, and Share.
@interface SGRLookEditor : UIViewController
- (instancetype)initWithItem:(SGRLookSheetItem *)item editing:(SGLook *)editing;
@end

// Where a server would be. Set a handler to answer look requests from one; nil answers from the
// phone. The handler runs on the main thread and must call `answer` once.
typedef void (^SGRLookServiceAnswer)(id json, NSError *error);
typedef void (^SGRLookServiceHandler)(NSString *path, NSDictionary *query, SGRLookServiceAnswer answer);
void SGRSetLookServiceHandler(SGRLookServiceHandler handler);

@interface SGRLookService : NSObject
+ (void)fetchListForKind:(NSString *)kind spotifyID:(NSString *)spotifyID account:(NSString *)account completion:(void (^)(SGLookList *list, NSError *error))completion;
+ (void)shareDraft:(SGLookDraft *)draft completion:(void (^)(SGLook *look, SGLookRefusal *refusal))completion;
+ (void)heartLook:(SGLook *)look hearted:(BOOL)hearted completion:(void (^)(BOOL ok))completion;
@end
