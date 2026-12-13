// An iOS app on a Mac has no motion sensors, but Spotify still starts CoreMotion
// managers. CoreMotion's MotionThread keeps a raw pointer to its client; when the
// Swift view that owns a manager goes away during a collection view update the
// thread messages freed memory (objc_msgSend isAccelerometerAvailable,
// EXC_BAD_ACCESS / PAC fault). Answer "unavailable" and accept no updates on a Mac
// so no motion thread is ever given a client to hold.
#import "Core/SGCore.h"
#import <objc/runtime.h>

static BOOL SGMotionOnMac(void) {
    if (@available(iOS 14.0, *)) {
        return NSProcessInfo.processInfo.isiOSAppOnMac || NSProcessInfo.processInfo.isMacCatalystApp;
    }
    return NO;
}

static BOOL SGMotionNo(id self, SEL _cmd) { return NO; }
static void SGMotionNothing(id self, SEL _cmd) { }

static void SGOverride(Class cls, SEL selector, IMP imp) {
    Method method = class_getInstanceMethod(cls, selector);
    if (!method) return;
    // Add an override when the method is inherited; only replace one the class owns,
    // so a superclass is never changed by mistake.
    if (!class_addMethod(cls, selector, imp, method_getTypeEncoding(method)))
        method_setImplementation(method, imp);
}

static void SGNeutralizeClass(const char *className, NSArray<NSString *> *noSels, NSArray<NSString *> *noopSels) {
    Class cls = objc_getClass(className);
    if (!cls) return;
    for (NSString *s in noSels)   SGOverride(cls, NSSelectorFromString(s), (IMP)SGMotionNo);
    for (NSString *s in noopSels) SGOverride(cls, NSSelectorFromString(s), (IMP)SGMotionNothing);
}

%ctor {
    if (!SGMotionOnMac()) return;

    SGNeutralizeClass("CMMotionManager",
        @[@"isAccelerometerAvailable", @"isGyroAvailable", @"isMagnetometerAvailable",
          @"isDeviceMotionAvailable", @"isAccelerometerActive", @"isGyroActive",
          @"isMagnetometerActive", @"isDeviceMotionActive"],
        // Stop methods matter as much as start methods: the main thread was blocked
        // in CoreMotion's dependency wait while tearing the manager down.
        @[@"startAccelerometerUpdates", @"startAccelerometerUpdatesToQueue:withHandler:",
          @"stopAccelerometerUpdates", @"startGyroUpdates", @"startGyroUpdatesToQueue:withHandler:",
          @"stopGyroUpdates", @"startMagnetometerUpdates", @"startMagnetometerUpdatesToQueue:withHandler:",
          @"stopMagnetometerUpdates", @"startDeviceMotionUpdates",
          @"startDeviceMotionUpdatesToQueue:withHandler:",
          @"startDeviceMotionUpdatesUsingReferenceFrame:",
          @"startDeviceMotionUpdatesUsingReferenceFrame:toQueue:withHandler:",
          @"stopDeviceMotionUpdates"]);

    SGNeutralizeClass("CMMotionActivityManager",
        @[@"isActivityAvailable"],
        @[@"startActivityUpdatesToQueue:withHandler:", @"stopActivityUpdates"]);

    SGNeutralizeClass("CMHeadphoneMotionManager",
        @[@"isDeviceMotionAvailable", @"isDeviceMotionActive"],
        @[@"startDeviceMotionUpdates", @"startDeviceMotionUpdatesToQueue:withHandler:", @"stopDeviceMotionUpdates"]);

    SGNeutralizeClass("CMPedometer",
        @[@"isStepCountingAvailable", @"isDistanceAvailable", @"isFloorCountingAvailable",
          @"isPaceAvailable", @"isCadenceAvailable", @"isPedometerEventTrackingAvailable"],
        @[@"startPedometerUpdatesFromDate:withHandler:", @"stopPedometerUpdates",
          @"queryPedometerDataFromDate:toDate:withHandler:",
          @"startPedometerEventUpdatesWithHandler:", @"stopPedometerEventUpdates"]);

    SGNeutralizeClass("CMAltimeter",
        @[@"isRelativeAltitudeAvailable", @"isAbsoluteAltitudeAvailable"],
        @[@"startRelativeAltitudeUpdatesToQueue:withHandler:", @"stopRelativeAltitudeUpdates",
          @"startAbsoluteAltitudeUpdatesToQueue:withHandler:", @"stopAbsoluteAltitudeUpdates"]);

    SGNeutralizeClass("CMBatchedSensorManager",
        @[@"isAccelerometerSupported", @"isDeviceMotionSupported"],
        @[@"startAccelerometerUpdates", @"stopAccelerometerUpdates",
          @"startDeviceMotionUpdates", @"stopDeviceMotionUpdates"]);

    SGNeutralizeClass("CMStepCounter",
        @[@"isStepCountingAvailable"],
        @[@"startStepCountingUpdatesToQueue:updateOn:withHandler:", @"stopStepCountingUpdates",
          @"queryStepCountStartingFrom:to:toQueue:withHandler:"]);

    SGLog(@"core motion: no motion sensors on a Mac, availability denied and updates disabled");
}
