#import "SGAutoMixCrossfade.h"
#import "SGAMXAutoMix.h"
#import "Core/SGCore.h"
#import <objc/message.h>

static __weak id sgPreferences;
static BOOL sgRestoreWhenSeen;

void SGAutoMixCrossfadeNoteInstance(id instance) {
    if (!instance) return;
    sgPreferences = instance;
    if (sgRestoreWhenSeen) {
        sgRestoreWhenSeen = NO;
        SGAutoMixCrossfadeRestore();
    }
}

void SGAutoMixCrossfadeRestoreWhenSeen(void) {
    if (sgPreferences) {
        SGAutoMixCrossfadeRestore();
    } else {
        sgRestoreWhenSeen = YES;
    }
}

static id SGAMXPreferences(void) {
    if (sgPreferences) return sgPreferences;
    Class cls = NSClassFromString(@"_TtC31Preferences_CorePreferencesImpl28SPTPreferencesImplementation");
    if (!cls) return nil;
    for (NSString *name in @[@"sharedInstance", @"standardUserDefaults", @"defaultPreferences"]) {
        SEL selector = NSSelectorFromString(name);
        if ([cls respondsToSelector:selector]) return ((id (*)(id, SEL))objc_msgSend)(cls, selector);
    }
    return nil;
}

typedef BOOL (*SGAMXGetBool)(id, SEL);
typedef NSInteger (*SGAMXGetInt)(id, SEL);
typedef void (*SGAMXSetBool)(id, SEL, BOOL);
typedef void (*SGAMXSetInt)(id, SEL, NSInteger);

void SGAutoMixCrossfadeApply(NSInteger milliseconds) {
    id preferences = SGAMXPreferences();
    if (!preferences || ![preferences respondsToSelector:@selector(setAudioCrossfadeTime:)] ||
        ![preferences respondsToSelector:@selector(setAudioCrossfade:)]) {
        SGLog(@"AutoMix: no preferences object, crossfade left alone");
        return;
    }
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    if (![store objectForKey:SGKeyAutoMixCrossfadeSaved]) {
        BOOL on = [preferences respondsToSelector:@selector(audioCrossfade)] &&
            ((SGAMXGetBool)objc_msgSend)(preferences, @selector(audioCrossfade));
        NSInteger time = [preferences respondsToSelector:@selector(audioCrossfadeTime)] ?
            ((SGAMXGetInt)objc_msgSend)(preferences, @selector(audioCrossfadeTime)) : 0;
        [store setObject:@{@"on": @(on), @"time": @(time)} forKey:SGKeyAutoMixCrossfadeSaved];
        SGLog(@"AutoMix: saved Spotify's crossfade (%d, %ld ms)", on, (long)time);
    }
    ((SGAMXSetInt)objc_msgSend)(preferences, @selector(setAudioCrossfadeTime:), milliseconds);
    ((SGAMXSetBool)objc_msgSend)(preferences, @selector(setAudioCrossfade:), milliseconds > 0);
}

void SGAutoMixCrossfadeRestore(void) {    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSDictionary *saved = [store objectForKey:SGKeyAutoMixCrossfadeSaved];
    if (![saved isKindOfClass:NSDictionary.class]) return;
    id preferences = SGAMXPreferences();
    if (!preferences || ![preferences respondsToSelector:@selector(setAudioCrossfadeTime:)] ||
        ![preferences respondsToSelector:@selector(setAudioCrossfade:)]) {
        SGLog(@"AutoMix: no preferences object, keeping the saved crossfade for next launch");
        return;
    }
    NSInteger time = [saved[@"time"] integerValue];
    BOOL on = [saved[@"on"] boolValue];
    ((SGAMXSetInt)objc_msgSend)(preferences, @selector(setAudioCrossfadeTime:), time);
    ((SGAMXSetBool)objc_msgSend)(preferences, @selector(setAudioCrossfade:), on);
    SGLog(@"AutoMix: put Spotify's crossfade back (%d, %ld ms)", on, (long)time);
    [store removeObjectForKey:SGKeyAutoMixCrossfadeSaved];
}

@implementation SGAutoMixCrossfade

+ (instancetype)shared {
    static SGAutoMixCrossfade *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [self new]; });
    return shared;
}

- (void)want:(NSInteger)milliseconds why:(NSString *)why {
    if (self.busy) return;
    self.busy = YES;
    self.applied = milliseconds;
    self.retries = 0;
    self.song = why;
    SGAutoMixCrossfadeApply(milliseconds);
    self.busy = NO;
}

- (void)judge:(id)value {
    if (self.applied <= 0 || self.retries >= 3) return;
    id preferences = SGAMXPreferences();
    if (!preferences || ![preferences respondsToSelector:@selector(audioCrossfadeTime)]) return;
    NSInteger current = ((SGAMXGetInt)objc_msgSend)(preferences, @selector(audioCrossfadeTime));
    if (current == self.applied) return;
    self.retries++;
    SGAutoMixCrossfadeApply(self.applied);
    SGLog(@"AutoMix: crossfade was %ld ms, asked again for %ld ms (%ld)",
          (long)current, (long)self.applied, (long)self.retries);
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    [self judge:state];
}

@end
