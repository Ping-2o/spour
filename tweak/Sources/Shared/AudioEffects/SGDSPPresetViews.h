// The presets as a strip of tiles: a small curve of the preset's equalizer, its name under it, and a ring
// around the one that matches what is set now. The strip scrolls sideways; a tile tapped calls `pick`.
#import <UIKit/UIKit.h>
#import "SGDSPPresets.h"

@interface SGDSPPresetTile : UIControl
@property (nonatomic, readonly) BOOL picked;
- (instancetype)initWithName:(NSString *)name gains:(NSArray<NSNumber *> *)gains;
// The width the tile wants in a strip.
- (CGFloat)fittingWidth;
@end

@interface SGDSPPresetStrip : UIScrollView
// `presets` are preset dictionaries (SGDSPPresets.h).
- (instancetype)initWithPresets:(NSArray<NSDictionary *> *)presets;
// The preset a tile was tapped for.
@property (nonatomic, copy) void (^pick)(NSDictionary *preset);
// Rings the tile matching the effects as they are now, if one does.
- (void)showMatch;
@end

@interface SGDSPPresetsCell : UITableViewCell
@property (nonatomic, strong) SGDSPPresetStrip *strip;
@end

// A small dark screen with a curve on it: the preset's response, lit in the accent colour when it is the
// one playing. `levels` is a run of doubles, one per point, in dB. The images are cached by key.
@interface SGDSPScreenView : UIImageView
@property (nonatomic, readonly) NSString *key;
@property (nonatomic, readonly) BOOL lit;
// `key` names what is drawn, for the cache; `levels` is the curve's points as doubles.
- (void)show:(NSString *)key levels:(NSData *)levels;
- (void)setLit:(BOOL)lit;
+ (NSDictionary<NSString *, UIImage *> *)images;
@end
