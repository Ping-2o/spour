// Mod Settings search: the field and the list of matches, over the pages of Mod Settings.
//
// The page tree is indexed as it is opened, not all at once: a page's rows are items, and a row that
// opens another page queues that page (SGSearchPending) to be looked into when the search needs it.
// A match searches the titles, the page a row sits on and its section, folded so case and accents do
// not matter. Opening a result opens the row's own page, on the same Spotify navigation stack.
//
// SGSearchRoot is the page itself; it is an SGPage so it can be pushed where the rest of Mod Settings
// goes. SGSearchIndex is the index, SGSearchItem one searchable row, SGSearchHit a result and
// SGSearchPending a page waiting to be looked into.
#import <UIKit/UIKit.h>
#import "Settings/SGPage.h"
#import "Settings/SGModPage.h"

@interface SGSearchItem : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *place;
@property (nonatomic, copy) NSString *category;
@property (nonatomic, strong) UIImage *tile;
@property (nonatomic, weak) SGModSection *section;
@property (nonatomic, copy) UIViewController *(^opens)(void);
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *folded;
@property (nonatomic, copy) NSString *english;
@property (nonatomic, copy) NSString *foldedEnglish;
@property (nonatomic, strong) id holder;
@property (nonatomic, copy) NSArray<NSString *> *titleWords;
@property (nonatomic, copy) NSArray<NSString *> *ownWords;
@property (nonatomic, copy) NSArray<NSString *> *placeWords;
@property (nonatomic) NSUInteger depth;
@end

@interface SGSearchHit : NSObject
@property (nonatomic, copy) NSString *uri;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSArray<NSString *> *titles;
@property (nonatomic, readonly) BOOL artistPage;
@end

@interface SGSearchPending : NSObject
@property (nonatomic, copy) UIViewController *(^open)(void);
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *trail;
@property (nonatomic, copy) NSString *category;
@property (nonatomic, strong) UIImage *tile;
@property (nonatomic) NSUInteger depth;
@end

@interface SGSearchIndex : NSObject
@property (nonatomic, readonly) NSArray<SGSearchItem *> *items;
- (instancetype)initWithRoot:(SGModPage *)root grew:(void (^)(void))grew;
// A row: its title, its own words, where it sits, its section, what opens it, the trail and its tile.
- (SGSearchItem *)addTitled:(NSString *)title own:(NSString *)own where:(NSString *)where section:(SGModSection *)section on:(UIViewController *(^)(void))open trail:(NSString *)trail tile:(UIImage *)tile;
- (void)add:(UIViewController *(^)(void))open on:(SGModSection *)section title:(NSString *)title;
- (void)queuePage:(UIViewController *(^)(void))open titled:(NSString *)title trail:(NSString *)trail category:(NSString *)category tile:(UIImage *)tile depth:(NSUInteger)depth;
- (void)lookIntoNextPage;
- (SGSearchPending *)next;
- (void)finish;
- (void)stop;
- (NSArray<SGSearchItem *> *)match:(NSString *)query;
- (NSArray<SGSearchItem *> *)matchWords:(NSArray<NSString *> *)words whole:(BOOL)whole;
- (SGSearchItem *)itemWithIdentifier:(NSString *)identifier;
- (SGSearchItem *)rootItemTitled:(NSString *)title;
@end

@interface SGSearchRoot : SGPage
- (instancetype)initWithTitle:(NSString *)title sections:(NSArray<SGModSection *> *)sections;
@end
