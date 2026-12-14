#import "VisualizerKeys.h"
#import "Core/SGPrefs.h"
#import "Shared/Shader/SGShaderCatalog.h"
#import "Shared/Visualizer/Visualizer.h"

NSNotificationName const SGRBarShaderDidChangeNotification = @"spotifyglass.redesign.tabbar.shaderDidChange";
NSNotificationName const SGRFluidLookDidChangeNotification = @"spotifyglass.redesign.player.fluidLookDidChange";

static void post(NSNotificationName name) {
    [NSNotificationCenter.defaultCenter postNotificationName:name object:nil];
}

static double number(NSString *key, double fallback) {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:key];
    return value ? [value doubleValue] : fallback;
}

SGRWarpLook SGRWarpLookNow(void) {
    SGRWarpLook look;
    look.speed = (float)number(SGRKeyFluidSpeed, 1);
    look.warp = (float)number(SGRKeyFluidWarp, 0.5);
    look.blur = (float)number(SGRKeyFluidBlur, 0.5);
    look.saturation = (float)number(SGRKeyFluidSaturation, 1);
    look.brightness = (float)number(SGRKeyFluidBrightness, 1);
    look.grain = (float)number(SGRKeyFluidGrain, 0.2);
    look.style = SGFlag(SGRKeyFluidApple, NO) ? 1 : 0;
    return look;
}

void SGRSetWarpLookValue(NSString *field, double value) {
    NSDictionary<NSString *, NSString *> *keys = @{
        @"speed": SGRKeyFluidSpeed, @"warp": SGRKeyFluidWarp, @"blur": SGRKeyFluidBlur,
        @"saturation": SGRKeyFluidSaturation, @"brightness": SGRKeyFluidBrightness, @"grain": SGRKeyFluidGrain,
    };
    NSString *key = keys[field];
    if (!key) return;
    [NSUserDefaults.standardUserDefaults setDouble:value forKey:key];
    post(SGRFluidLookDidChangeNotification);
}

BOOL SGRWarpOn(void) {
    return SGFlag(SGRKeyWarp, YES);
}

BOOL SGRBarShaderOn(void) {
    return SGFlag(SGRKeyBarShader, NO);
}

BOOL SGRBarShaderAllowed(void) {
    return SGRBarShaderOn() && SGFlag(SGRKeyBarShadersGate, YES);
}

NSString *SGRBarShaderID(void) {
    NSString *stored = [NSUserDefaults.standardUserDefaults stringForKey:SGRKeyBarShaderID];
    if ([stored isEqualToString:@"default"]) stored = nil;
    SGShaderEntry *entry = [SGShaderCatalog.sharedCatalog entryNamed:stored kind:@"bar" fallback:@"BarWaveform"];
    return entry.name ?: @"BarWaveform";
}

void SGRSetBarShaderID(NSString *identifier) {
    if (identifier.length) [NSUserDefaults.standardUserDefaults setObject:identifier forKey:SGRKeyBarShaderID];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:SGRKeyBarShaderID];
    post(SGRBarShaderDidChangeNotification);
}

NSString *SGRSceneShaderID(void) {
    NSString *stored = SGVisualizerShaderID();
    if ([stored isEqualToString:@"default"]) stored = nil;   // the sentinel is no choice, not an error
    SGShaderEntry *entry = [SGShaderCatalog.sharedCatalog entryNamed:stored kind:@"scene" fallback:@"Bars"];
    return entry.name ?: @"Bars";
}
