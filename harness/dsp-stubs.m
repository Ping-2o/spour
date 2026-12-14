// Stands in for the Audio effects engine in harnesses that only draw the speed and pitch menu:
// the three readouts SpeedPitchMenu.x asks of the DSP settings, backed by the real keys.
#import <Foundation/Foundation.h>
#import "Core/SGCore.h"
#import "Shared/AudioEffects/AudioEffects.h"

BOOL SGDSPSwitch(NSString *key) {
    return [NSUserDefaults.standardUserDefaults boolForKey:key];
}

double SGDSPNumber(NSString *key) {
    return [NSUserDefaults.standardUserDefaults doubleForKey:key];
}

void SGDSPSetReverbAmount(double amount) {
    [NSUserDefaults.standardUserDefaults setDouble:amount forKey:SGKeyDSPReverbAmount];
}
