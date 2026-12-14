// The redesign's shader keys that are not the Visualizer's own: the tab bar's shader and the fluid
// look of the player's artwork. They start with "spotifyglass.redesign." and are declared here so the
// bar shader and the warp layer read the same names.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#define SGRKeyBarShader            @"spotifyglass.redesign.tabbar.shader"
#define SGRKeyBarShaderID          @"spotifyglass.redesign.tabbar.shaderID"
#define SGRKeyBarShaderDemo        @"spotifyglass.redesign.tabbar.shaderDemo"
#define SGRKeyBarShaderStoreShown  @"spotifyglass.redesign.tabbar.shaderStoreShown"
#define SGRKeyBarShadersGate       @"spotifyglass.redesign.tabbar.shaders.gate"

#define SGRKeyWarp                 @"spotifyglass.redesign.warp"

#define SGRKeyFluidApple           @"spotifyglass.redesign.player.fluid.apple"
#define SGRKeyFluidSpeed           @"spotifyglass.redesign.player.fluid.speed"
#define SGRKeyFluidWarp            @"spotifyglass.redesign.player.fluid.warp"
#define SGRKeyFluidGrain           @"spotifyglass.redesign.player.fluid.grain"
#define SGRKeyFluidBlur            @"spotifyglass.redesign.player.fluid.blur"
#define SGRKeyFluidSaturation      @"spotifyglass.redesign.player.fluid.saturation"
#define SGRKeyFluidBrightness      @"spotifyglass.redesign.player.fluid.brightness"

extern NSNotificationName const SGRBarShaderDidChangeNotification;      // tabbar.shaderDidChange
extern NSNotificationName const SGRFluidLookDidChangeNotification;      // player.fluidLookDidChange

// The fluid look, as the warp layer holds it: the six numbers and a style. Chroma keeps it in one
// struct (the dump's `{?=ffffffq}`); `style` is 1 when the Apple-style fluid is on, 0 for the mod's.
typedef struct {
    float speed, warp, blur, saturation, brightness, grain;
    NSInteger style;
} SGRWarpLook;

SGRWarpLook SGRWarpLookNow(void);
void SGRSetWarpLookValue(NSString *field, double value);
BOOL SGRWarpOn(void);
BOOL SGRBarShaderOn(void);
// Whether the tab bar shader may be shown at all: the gate is on and a shader is picked.
BOOL SGRBarShaderAllowed(void);

// The shader each picker chose, by Chroma catalog name: the tab bar's (BarWaveform when none) and
// the Visualizer's scene (Bars when none or when the stored one is gone). Setting one posts the
// matching change notification so the drawn layers reload at once.
NSString *SGRBarShaderID(void);
void SGRSetBarShaderID(NSString *identifier);
NSString *SGRSceneShaderID(void);
