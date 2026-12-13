// The audio presets' pages: the store of built-in, saved and community presets, one preset's own page,
// and the headphones' AutoEq corrections. Rows are Settings' look; the presets themselves are a strip of
// tiles (SGDSPPresetViews.h) over the model in SGDSPPresets.h.
#import <UIKit/UIKit.h>
#import "Settings/SGPage.h"
#import "SGDSPPresets.h"

// The store, on one tab of it, with an optional search already typed.
@interface SGDSPPresetStore : SGPage
- (instancetype)initWithTab:(SGDSPPresetKind)tab;
- (void)setStartingQuery:(NSString *)query;
@end

// One preset: apply it, and for one saved here rename, update, publish and delete it.
@interface SGDSPMyPreset : SGPage
- (instancetype)initWithID:(NSString *)identifier;
@end

// AutoEq's corrections kept in the Headphones library, searched by name.
@interface SGDSPHeadphoneList : SGPage
@end

// A Liveprog script, read only: the text of the file `name` in the Liveprog library, checked against
// `sha256` when it is known.
@interface SGDSPScriptPage : SGPage
- (instancetype)initWithHash:(NSString *)sha256 name:(NSString *)name;
@end

// What the preset rows of the Audio effects page read out: the preset that matches, or "Custom".
NSString *SGDSPPresetSummaryText(void);
