// Keeps hold of Spotify's preferences object so AutoMix can read and put back the crossfade
// setting. Shared/AdBlock's Crossfade.x already hooks the same class for the Premium spoof; this
// hook only notes the instance (and restores a value left behind when AutoMix is off).
#import "Core/SGCore.h"
#import "SGAMXAutoMix.h"
#import "SGAutoMixCrossfade.h"
#import "SGAutoMixRemoteConfig.h"

%hook _TtC31Preferences_CorePreferencesImpl28SPTPreferencesImplementation

- (BOOL)audioCrossfade {
    SGAutoMixCrossfadeNoteInstance(self);
    return %orig;
}

- (NSInteger)audioCrossfadeTime {
    SGAutoMixCrossfadeNoteInstance(self);
    return %orig;
}

- (void)setAudioCrossfade:(BOOL)on {
    SGAutoMixCrossfadeNoteInstance(self);
    %orig;
}

- (void)setAudioCrossfadeTime:(NSInteger)time {
    SGAutoMixCrossfadeNoteInstance(self);
    %orig;
}

%end

%ctor {
    %init;
    SGRequireClasses(@[@"_TtC31Preferences_CorePreferencesImpl28SPTPreferencesImplementation"]);
    // A previous run may have died before putting the person's crossfade back.
    if (!SGAMXEnabled()) {
        SGAutoMixRemoteConfigRestore();
        SGAutoMixCrossfadeRestoreWhenSeen();
    }
}
