// Logos, the redesign's: a logo is an image with where it came from, and a logo shader is what draws
// it (a preset of Metal source, its manifest and values).
//
// Chroma's logo service talks to chroma.pw. Spour has no such backend: the local store under
// Application Support/Spour/Logos answers, and SGRSetLookServiceHandler() (SGRLookKit.h) is the one
// hook a service would plug into. No network call is made here.
//
// Threading: the models and the store are safe anywhere; the shader view and the sheets are main
// thread only.
#import <UIKit/UIKit.h>

@class SGShaderParam, SGShaderText, SGShaderImage;

#define SGRKeyLogoOwn @"spotifyglass.redesign.logoOwn"
#define SGRKeyLogoOwnShares @"spotifyglass.redesign.logoOwnShares"
#define SGRKeyLogoOwnRules @"spotifyglass.redesign.logoOwnRules"
#define SGRKeyLogoPicks @"spotifyglass.redesign.logoPicks"
#define SGRKeyLogoShader @"spotifyglass.redesign.logoShader"
#define SGRKeyLogoEditor @"spotifyglass.redesign.logo-editor"
#define SGRKeyLogoEditorFit @"spotifyglass.redesign.logo-editor.fit"
// What they were called before they took the redesign prefix; the Covers & looks page moves them over.
#define SGRKeyLogoShaderWas @"spotifyglass.logoShader"
#define SGRKeyLogoEditorWas @"spotifyglass.logo-editor"
#define SGRKeyLogoEditorFitWas @"spotifyglass.logo-editor.fit"

BOOL SGRLogoOwnEnabled(void);
BOOL SGRLogoOwnSharesEnabled(void);

// A logo: its image, who made it, the page it came from, and whether it is for dark pages.
@interface SGLogo : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *source;
@property (nonatomic, copy) NSString *license;
@property (nonatomic, copy) NSString *author;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, strong) NSURL *page;
@property (nonatomic) CGSize size;
@property (nonatomic) BOOL background;
@property (nonatomic) BOOL dark;
@property (nonatomic) BOOL own;
+ (instancetype)logoFromJSON:(NSDictionary *)json;
- (NSDictionary *)JSONObject;
@end

@interface SGLogoList : NSObject
@property (nonatomic, copy) NSArray<SGLogo *> *logos;
@property (nonatomic, copy) NSString *chosen;
@property (nonatomic, strong) NSDate *fetched;
@property (nonatomic, copy) NSString *account;
@property (nonatomic, readonly) SGLogo *firstForDarkPage;
- (SGLogo *)logoWithIdentifier:(NSString *)identifier;
- (SGLogo *)firstForDarkPageFrom:(NSArray<SGLogo *> *)logos;
@end

// The rules a logo is accepted under: a version, where they are written, what they say, and the
// version the person accepted.
@interface SGLogoRules : NSObject
@property (nonatomic) NSInteger version;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic, copy) NSArray<NSString *> *points;
@property (nonatomic, strong) NSNumber *accepted;
+ (instancetype)rulesFrom:(NSDictionary *)json;
@end

// A logo shader preset: Metal source, its manifest, the parameters it takes and the labels for them.
@interface SGLogoShaderPreset : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic) NSInteger version;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *keywords;
@property (nonatomic, copy) NSArray<NSString *> *tags;
@property (nonatomic, strong) NSDictionary *manifest;
@property (nonatomic, copy) NSArray *params;
@property (nonatomic) double pad;
@property (nonatomic, assign) const char *msl;
// The inputs the shader's manifest declares, as the shared parameter model reads them.
@property (nonatomic, readonly) NSArray<SGShaderParam *> *paramInputs;
@property (nonatomic, readonly) NSArray<SGShaderText *> *textInputs;
@property (nonatomic, readonly) NSArray<SGShaderImage *> *imageInputs;
- (NSString *)labelOfParam:(NSString *)param;
- (NSString *)labelOfOption:(NSString *)option;
- (BOOL)matches:(NSString *)text;
+ (instancetype)presetFromJSON:(NSDictionary *)json;
+ (NSArray<SGLogoShaderPreset *> *)builtInPresets;
@end

// Draws a logo through a shader. A preset named from Chroma's catalog is resolved through
// SGShaderCatalog and drawn by Chroma's own Metal program (logo texture at slot 10); when the
// shader cannot be compiled the view falls back to drawing the logo with its key colour and a light
// sweep, and the reason is logged. The shader's clock, level and screen questions are the same
// either way.
@interface SGLogoShaderView : UIView
@property (nonatomic, readonly) BOOL drawing;
@property (nonatomic, readonly) BOOL usingShader;   // YES when the Metal program draws, not the stand-in
@property (nonatomic) double pad;
@property (nonatomic, readonly) BOOL externalClock;
@property (nonatomic, readonly) BOOL paused;
@property (nonatomic, copy) void (^drawingChanged)(void);
@property (nonatomic, strong) UIImage *picture;
@property (nonatomic, readonly) BOOL hearsPlayback;
- (instancetype)initWithLogo:(UIImage *)logo key:(NSString *)key;
- (instancetype)initWithShader:(id)shader hash:(NSString *)hash logo:(UIImage *)logo key:(NSString *)key;
- (instancetype)initWithPreset:(SGLogoShaderPreset *)preset values:(NSDictionary *)values logo:(UIImage *)logo key:(NSString *)key;
- (instancetype)initWithMSL:(NSString *)msl manifest:(NSDictionary *)manifest logo:(UIImage *)logo key:(NSString *)key;
- (void)take:(NSString *)msl manifest:(NSDictionary *)manifest values:(NSDictionary *)values;
- (void)setPresetValues:(NSDictionary *)values;
- (void)fail;
- (void)setPicture:(UIImage *)picture;
- (BOOL)allowed;
- (BOOL)held;
- (void)setDrawing:(BOOL)drawing;
- (void)update;
- (void)tiltOn;
- (void)conditionsChanged;
- (void)wentAway;
- (void)cameBack;
- (void)setPaused:(BOOL)paused;
- (void)setExternalClock:(BOOL)external;
- (void)setHearsPlayback:(BOOL)hears;
- (void)tick:(CADisplayLink *)link;
- (BOOL)onScreen;
- (BOOL)drawAt:(double)time;
- (void)pack:(double)time dt:(double)dt;
- (BOOL)render;
- (void)measured:(double)time;
@end

@interface SGLogoShaderTicker : NSObject
@property (nonatomic, strong) SGLogoShaderView *view;
- (void)tick:(CADisplayLink *)link;
@end

// A logo uploaded to the service, and what became of it.
@interface SGLogoUpload : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *spotifyID;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *reason;
@property (nonatomic, copy) NSString *replaces;
@property (nonatomic) NSInteger state;
@property (nonatomic, strong) NSURL *url;
@property (nonatomic) NSInteger width;
@property (nonatomic) NSInteger height;
@property (nonatomic) NSInteger picks;
@property (nonatomic) BOOL animated;
@property (nonatomic) BOOL removalRequested;
@property (nonatomic) BOOL removalDeclined;
@property (nonatomic, strong) NSDate *created;
@property (nonatomic, strong) NSDate *decided;
+ (instancetype)uploadFrom:(NSDictionary *)json;
@end

// A logo in the sheet: its picture, a tick when chosen, and its name.
@interface SGRLogoCard : UIControl
@property (nonatomic, copy) NSString *pick;
@property (nonatomic, strong) SGLogo *logo;
@property (nonatomic, readonly) UIImageView *picture;
@property (nonatomic, readonly) UILabel *words;
- (instancetype)initWithLight:(BOOL)light;
- (instancetype)initSquare;
- (void)setChosen:(BOOL)chosen;
@end

@interface SGRLogoEffectTile : UIControl
@property (nonatomic, strong) SGLogoShaderPreset *preset;
@property (nonatomic) BOOL own;
@property (nonatomic, copy) NSString *keywords;
- (instancetype)initWithPreset:(SGLogoShaderPreset *)preset own:(BOOL)own logo:(UIImage *)logo backdrop:(UIImage *)backdrop title:(NSString *)title;
@end

// The shader picker: a search field over a grid of effect tiles.
@interface SGRLogoEffectPicker : UIViewController
- (instancetype)initWithLogo:(UIImage *)logo backdrop:(UIImage *)backdrop current:(NSString *)current picked:(void (^)(SGLogoShaderPreset *preset))picked;
@end

// The editor for a shader of one's own: Metal source and manifest, compiled on Compile.
@interface SGRLogoOwnShader : UIViewController
- (instancetype)initWithStart:(NSDictionary *)start compiled:(void (^)(NSDictionary *preset))compiled;
@end

// The rules, read before a logo is shared.
@interface SGRLogoRulesSheet : UIViewController
- (instancetype)initWithPoints:(NSArray<NSString *> *)points url:(NSURL *)url answer:(void (^)(BOOL accepted))answer;
@end

// The logo sheet for an item: what the service has, what the phone has, and adding one of your own.
@interface SGRLogoSheet : UIViewController
- (instancetype)initWithKind:(NSString *)kind spotifyID:(NSString *)spotifyID name:(NSString *)name apple:(NSURL *)apple appleDark:(BOOL)appleDark current:(NSString *)current picked:(void (^)(SGLogo *logo))picked;
- (instancetype)initPresentedWithKind:(NSString *)kind spotifyID:(NSString *)spotifyID name:(NSString *)name apple:(NSURL *)apple appleDark:(BOOL)appleDark current:(NSString *)current picked:(void (^)(SGLogo *logo))picked;
@end
