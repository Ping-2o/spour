// The lyrics look's values, and the per-track timing offset (LyricsLook.h), as stored in
// NSUserDefaults under `spotifyglass.redesign.lyricsLook.*`.
#import "Core/SGCore.h"
#import "LyricsLook.h"

NSNotificationName const SGRLyricsLookDidChangeNotification = @"spotifyglass.redesign.lyricsLookDidChange";
NSNotificationName const SGRLyricsOffsetDidChangeNotification = @"spotifyglass.redesign.lyricsOffsetDidChange";

static NSString *const SGRLyricsOffsetsKey = @"spotifyglass.redesign.lyricsOffset";

static NSString *lookKey(NSString *field) {
    return [@"spotifyglass.redesign.lyricsLook." stringByAppendingString:field];
}

static NSDictionary<NSString *, NSNumber *> *lookDefaults(void) {
    static NSDictionary<NSString *, NSNumber *> *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defaults = @{
            @"size": @1, @"otherScale": @0.72, @"spacing": @1,
            @"glow": @0.35, @"glowSpread": @0.5, @"wave": @0.3,
            @"blur": @0.6, @"smoothness": @0.5, @"sync": @0.5,
            @"fade": @0.5, @"cascade": @0.5, @"dim": @0.45,
            @"edge": @0.5, @"lift": @0.5,
            @"backingAlpha": @0.6, @"backingScale": @0.7,
            @"style": @1, @"styleOwn": @0, @"syncByOutput": @0,
        };
    });
    return defaults;
}

NSDictionary<NSString *, NSNumber *> *SGRLyricsLookDefaults(void) {
    return lookDefaults();
}

static void lookChanged(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGRLyricsLookDidChangeNotification object:nil];
}

double SGRLyricsLookValue(NSString *field, double fallback) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:lookKey(field)];
    return [stored isKindOfClass:NSNumber.class] ? [stored doubleValue] : fallback;
}

void SGRSetLyricsLookValue(NSString *field, double value) {
    [NSUserDefaults.standardUserDefaults setDouble:value forKey:lookKey(field)];
    [NSUserDefaults.standardUserDefaults setBool:YES forKey:lookKey(@"styleOwn")];
    lookChanged();
}

BOOL SGRLyricsLookFlag(NSString *field, BOOL fallback) {
    id stored = [NSUserDefaults.standardUserDefaults objectForKey:lookKey(field)];
    return stored ? [stored boolValue] : fallback;
}

void SGRSetLyricsLookFlag(NSString *field, BOOL value) {
    [NSUserDefaults.standardUserDefaults setBool:value forKey:lookKey(field)];
    lookChanged();
}

static double storedOr(NSString *field, double fallback) {
    return SGRLyricsLookValue(field, fallback);
}

SGRLyricsLookValues SGRLyricsLookNow(void) {
    NSDictionary<NSString *, NSNumber *> *defaults = lookDefaults();
    SGRLyricsLookValues look;
    look.size = storedOr(@"size", defaults[@"size"].doubleValue);
    look.otherScale = storedOr(@"otherScale", defaults[@"otherScale"].doubleValue);
    look.spacing = storedOr(@"spacing", defaults[@"spacing"].doubleValue);
    look.glow = storedOr(@"glow", defaults[@"glow"].doubleValue);
    look.glowSpread = storedOr(@"glowSpread", defaults[@"glowSpread"].doubleValue);
    look.wave = storedOr(@"wave", defaults[@"wave"].doubleValue);
    look.blur = storedOr(@"blur", defaults[@"blur"].doubleValue);
    look.smoothness = storedOr(@"smoothness", defaults[@"smoothness"].doubleValue);
    look.sync = storedOr(@"sync", defaults[@"sync"].doubleValue);
    look.fade = storedOr(@"fade", defaults[@"fade"].doubleValue);
    look.cascade = storedOr(@"cascade", defaults[@"cascade"].doubleValue);
    look.dim = storedOr(@"dim", defaults[@"dim"].doubleValue);
    look.edge = storedOr(@"edge", defaults[@"edge"].doubleValue);
    look.lift = storedOr(@"lift", defaults[@"lift"].doubleValue);
    look.backingAlpha = storedOr(@"backingAlpha", defaults[@"backingAlpha"].doubleValue);
    look.backingScale = storedOr(@"backingScale", defaults[@"backingScale"].doubleValue);
    look.style = (NSInteger)storedOr(@"style", defaults[@"style"].doubleValue);
    look.styleOwn = SGRLyricsLookFlag(@"styleOwn", NO);
    look.syncByOutput = SGRLyricsLookFlag(@"syncByOutput", NO);
    return look;
}

// The three looks, as the values that tell them apart. Everything else keeps its default.
static NSDictionary<NSString *, NSNumber *> *presetValues(NSInteger preset) {
    switch (MIN(MAX(preset, 0), 2)) {
        case 0: return @{@"glow": @0.15, @"glowSpread": @0.4, @"wave": @0.15, @"blur": @0.45,
                        @"cascade": @0.3, @"lift": @0.3, @"dim": @0.55};
        case 2: return @{@"glow": @0.7, @"glowSpread": @0.7, @"wave": @0.5, @"blur": @0.8,
                        @"cascade": @0.75, @"lift": @0.8, @"dim": @0.35};
        default: return @{@"glow": @0.35, @"glowSpread": @0.5, @"wave": @0.3, @"blur": @0.6,
                         @"cascade": @0.5, @"lift": @0.5, @"dim": @0.45};
    }
}

void SGRApplyLyricsLookPreset(NSInteger preset) {
    preset = MIN(MAX(preset, 0), 2);
    // A preset is the whole look, not a patch on the last one: every value goes back to its default
    // and then the preset's own are written.
    for (NSString *field in lookDefaults()) [NSUserDefaults.standardUserDefaults removeObjectForKey:lookKey(field)];
    [presetValues(preset) enumerateKeysAndObjectsUsingBlock:^(NSString *field, NSNumber *value, BOOL *stop) {
        [NSUserDefaults.standardUserDefaults setDouble:value.doubleValue forKey:lookKey(field)];
    }];
    [NSUserDefaults.standardUserDefaults setInteger:preset forKey:lookKey(@"style")];
    [NSUserDefaults.standardUserDefaults setBool:NO forKey:lookKey(@"styleOwn")];
    lookChanged();
}

void SGRResetLyricsLook(void) {
    for (NSString *field in lookDefaults()) [NSUserDefaults.standardUserDefaults removeObjectForKey:lookKey(field)];
    lookChanged();
}

#pragma mark - Timing offset

static NSDictionary<NSString *, NSNumber *> *storedOffsets(void) {
    NSDictionary *offsets = [NSUserDefaults.standardUserDefaults dictionaryForKey:SGRLyricsOffsetsKey];
    return [offsets isKindOfClass:NSDictionary.class] ? offsets : @{};
}

double SGRLyricsOffsetForTrack(NSString *trackID) {
    if (!trackID.length) return 0;
    NSDictionary<NSString *, NSNumber *> *offsets = storedOffsets();
    return [offsets[trackID] doubleValue];
}

void SGRSetLyricsOffsetForTrack(NSString *trackID, double seconds) {
    if (!trackID.length) return;
    NSMutableDictionary<NSString *, NSNumber *> *offsets = [storedOffsets() mutableCopy];
    if (fabs(seconds) < 0.005) [offsets removeObjectForKey:trackID];
    else offsets[trackID] = @(seconds);
    [NSUserDefaults.standardUserDefaults setObject:offsets forKey:SGRLyricsOffsetsKey];
    [NSNotificationCenter.defaultCenter postNotificationName:SGRLyricsOffsetDidChangeNotification object:trackID];
}

void SGRResetLyricsOffsetForTrack(NSString *trackID) {
    SGRSetLyricsOffsetForTrack(trackID, 0);
}
