// What the shader store knows about one shader: its manifest (name, author, parameters, texts,
// images), what installing it left, and how the bar may draw it. SGShaderRefresh is the answer to
// one refresh of the store: what came, went or changed, and what broke.
#import <Foundation/Foundation.h>

typedef NS_ENUM(NSInteger, SGShaderKind) {
    SGShaderKindVisualizer = 0,
    SGShaderKindLyrics,
    SGShaderKindTabBar,
    SGShaderKindLockScreen,
};

@interface SGShaderInfo : NSObject
@property (nonatomic, copy) NSString *identifier, *name, *author, *version, *summary;
@property (nonatomic) SGShaderKind kind;
@property (nonatomic) double frameRate, scale;
@property (nonatomic) NSUInteger uses;
@property (nonatomic, copy) NSArray *params, *texts, *images;
@property (nonatomic) BOOL needsLyrics;
@property (nonatomic, strong) NSDate *installed;
@property (nonatomic) NSUInteger barLayers;
@property (nonatomic) double barOverflow, barIdle;
@property (nonatomic, copy) NSString *damage, *owner, *heldSource;
@property (nonatomic) NSUInteger previewSession;
// Why the shader cannot be used, nil when it can: its damage, or the identifier it is missing.
@property (nonatomic, readonly) NSString *problem;
// The mod's own: reads what the store kept, one shader's manifest as a dictionary.
+ (instancetype)infoWithDictionary:(NSDictionary *)dictionary;
+ (NSArray<SGShaderInfo *> *)infosWithDictionaries:(NSArray<NSDictionary *> *)dictionaries;
@end

@interface SGShaderRefresh : NSObject
@property (nonatomic) NSUInteger added, updated, removed, downloadsUpdated, takenDown;
@property (nonatomic, copy) NSArray *problems;
@property (nonatomic, strong) NSError *error;
// One line for the page: the counts that are not zero, or the error.
@property (nonatomic, readonly) NSString *summary;
@end
