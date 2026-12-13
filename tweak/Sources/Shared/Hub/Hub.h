// The Hub's data, ported from Chroma: everything the community screens show and the few things they
// remember, with no view in it. Chroma's Hub, news and account talk to chroma.pw; spour has no
// backend, so every fetch goes through one seam, SGHubServiceHandlerHook, which answers nil here and
// leaves the bundled local content in place. Nothing in this file opens a socket.
//
//     Hub.m   the models, the local content, the service seam and the saved account
//
// Keys keep Chroma's names, so a phone that ran Chroma keeps its saved profile, its read news and
// where it left the account drawer.
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

#define SGHubKeyNews            @"spotifyglass.news"
#define SGHubKeyNewsFetched     @"spotifyglass.news.fetched"
#define SGHubKeyNewsWaitUntil   @"spotifyglass.news.waitUntil"
#define SGHubKeyNewsSeen        @"spotifyglass.news.seen"
#define SGHubKeyNewsDismissed   @"spotifyglass.news.dismissed"
#define SGHubKeyNewsPopped      @"spotifyglass.news.popped"
#define SGHubKeyAccountProfile  @"spotifyglass.account.profile"
#define SGHubKeyAccountFirst    @"spotifyglass.redesign.accountFirst"
#define SGHubKeyAccountSheet    @"spotifyglass.redesign.accountSheet"
#define SGHubKeyAccountHalf     @"spotifyglass.account.half"

// The account drawer's own file, in the app's Library directory.
extern NSString *const SGHubAccountDrawerFile;

// Where the community lives. Opened by the Hub's rows and the account drawer, never fetched.
extern NSString *const SGHubSiteURL;      // https://chroma.pw
extern NSString *const SGHubDiscordURL;   // https://discord.gg/chroma
extern NSString *const SGHubKoFiURL;      // https://ko-fi.com/chroma
extern NSString *const SGHubGitHubURL;    // https://github.com/chroma-pw

typedef NS_ENUM(NSInteger, SGHubKind) {
    SGHubKindLook = 0,
    SGHubKindShader,
    SGHubKindLyrics,
    SGHubKindLockScreen,
    SGHubKindTabBar,
    SGHubKindFont,
    SGHubKindPreset,
};
NSString *SGHubKindName(SGHubKind kind);

// One shared thing: a look, shader, lyric style, lock screen style, tab bar, font or preset. Chroma
// builds these from the store's JSON; here they are built from the bundled content, and `shared`
// keeps the same shape so a service can hand one back unchanged.
@interface SGHubItem : NSObject
@property (nonatomic, copy) NSString *key;
@property (nonatomic, copy) NSString *serverID;
@property (nonatomic) SGHubKind kind;
@property (nonatomic, copy) NSDictionary *shared;
@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSString *author;
@property (nonatomic, readonly) NSString *handle;
@property (nonatomic, readonly, nullable) NSDate *published;
@property (nonatomic, readonly) NSInteger hearts;
@property (nonatomic, readonly) NSInteger phones;
@property (nonatomic, readonly) NSInteger week;
@property (nonatomic, readonly) NSInteger before;
@property (nonatomic, readonly) NSInteger recent;
@property (nonatomic, readonly, nullable) NSString *libraryID;
+ (instancetype)itemWithKind:(SGHubKind)kind shared:(NSDictionary *)shared;
+ (instancetype)itemWithKind:(SGHubKind)kind identifier:(NSString * _Nullable)identifier shared:(NSDictionary *)shared;
@end

// A shelf of items: what the Hub's sections are made of.
@interface SGHubShelf : NSObject
@property (nonatomic) SGHubKind kind;
@property (nonatomic, copy) NSString *list;      // "trending", "most", "fresh", a kind name
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSArray<SGHubItem *> *items;
@property (nonatomic, copy, nullable) void (^store)(SGHubItem *item);
@property (nonatomic, copy, nullable) NSDate *fetched;
@property (nonatomic) BOOL fetching;
@end

// One section of the Hub page: the part it belongs to and the shelf it shows.
@interface SGHubSection : NSObject
@property (nonatomic) NSInteger part;   // 0 hero, 1 trending, 2 shelf, 3 people, 4 news, 5 setup...
@property (nonatomic, strong) SGHubShelf *shelf;
@property (nonatomic) SGHubKind kind;
@end

// A maker's row on their page, and a search result row: a device frame and the items on it.
@interface SGHubMakerRow : NSObject
@property (nonatomic) NSInteger device;
@property (nonatomic, copy) NSArray<SGHubItem *> *items;
@end

@interface SGHubSearchRow : NSObject
@property (nonatomic) NSInteger device;
@property (nonatomic, copy) NSMutableArray<SGHubItem *> *items;
@end

// Someone who shares things.
@interface SGHubPerson : NSObject
@property (nonatomic, copy) NSString *handle;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong, nullable) NSDate *joined;
@property (nonatomic) NSInteger items;
@property (nonatomic) NSInteger hearts;
@property (nonatomic) NSInteger phones;
@property (nonatomic, copy) NSArray<SGHubItem *> *works;
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *counts;
@end

// A row of the "Your setup" grid: what it is and what it opens.
@interface SGHubSetupTile : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *value;
@property (nonatomic, copy) NSString *symbol;
@property (nonatomic, copy, nullable) UIImage *(^picture)(void);
@property (nonatomic, copy, nullable) UIViewController *(^page)(void);
@end

// One piece of news, from Chroma's news feed; `important` is the kind that interrupts.
@interface SGNewsItem : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *severity;
@property (nonatomic, copy) NSString *headline;
@property (nonatomic, copy) NSString *message;
@property (nonatomic, copy) NSString *buttonLabel;
@property (nonatomic, copy) NSString *buttonTarget;
@property (nonatomic, copy) NSString *buttonValue;
@property (nonatomic, strong) NSDate *startsAt;
@property (nonatomic, strong) NSDate *endsAt;
@property (nonatomic, strong) NSDate *eventAt;
@property (nonatomic) BOOL important;
@end

// The Hub's home feed: the hero, the rows and the people.
@interface SGHubHome : NSObject
@property (nonatomic, copy) NSArray<SGHubItem *> *hero;
@property (nonatomic) NSInteger heroDays;
@property (nonatomic, copy) NSArray<SGHubItem *> *trending;
@property (nonatomic, copy) NSArray<SGHubItem *> *most;
@property (nonatomic, copy) NSArray<SGHubItem *> *rising;
@property (nonatomic, copy) NSArray<SGHubItem *> *fresh;
@property (nonatomic) NSInteger freshCount;
@property (nonatomic) NSInteger freshDays;
@property (nonatomic, copy) NSDictionary<NSString *, SGHubShelf *> *rows;
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *counts;
@property (nonatomic, copy) NSArray<SGHubPerson *> *people;
@property (nonatomic, readonly, getter=isEmpty) BOOL empty;
@end

// SG hubServiceHandler(): the one place a backend would sit. Chroma's hub/news/community asks
// chroma.pw; spour has none, so this answers nil and SGHubFetch serves the bundled content. A build
// that has a service sets a handler; nothing here makes a network call on its own.
typedef id _Nullable (^SGHubServiceHandler)(NSString *path, NSDictionary * _Nullable query);
SGHubServiceHandler _Nullable SGHubServiceHandlerHook(void);
void SGHubServiceHandlerSet(SGHubServiceHandler _Nullable handler);
// `path` names what is asked for ("home", "news", "looks", "makers", "people", "search", ...).
id _Nullable SGHubFetch(NSString *path, NSDictionary * _Nullable query);

// The bundled content, also reachable directly.
SGHubHome *SGHubLocalHome(void);
NSArray<SGNewsItem *> *SGHubLocalNews(void);
NSArray<SGHubItem *> *SGHubLocalItems(void);
NSArray<SGHubPerson *> *SGHubLocalPeople(void);
NSArray<SGHubItem *> *SGHubLocalMakers(NSString *order);
NSArray<NSString *> *SGHubReleaseNotes(void);

// The account the drawer shows: the saved profile (a dictionary with "name", "handle", "subtitle",
// "photo" as PNG data, "avatar" as PNG data) and the faces seen beside names.
NSDictionary * _Nullable SGHubSavedProfile(void);
void SGHubSaveProfile(NSDictionary * _Nullable profile);
NSArray<NSDictionary *> *SGHubSavedFaces(void);
void SGHubSaveFaces(NSArray<NSDictionary *> *faces);
NSString *SGHubAccountDrawerPath(void);
NS_ASSUME_NONNULL_END
