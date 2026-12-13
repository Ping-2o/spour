// CoreMotion for head gestures: the headphone motion manager and the attitude it reports.
//
// It is imported from the SDK rather than declared by hand: a hand-made copy of CMHeadphoneMotionManager
// trips clang's module check under -Werror ("must be imported from module 'CoreMotion'"), and the SDK
// header is the one that matches the iOS it is built against. Nothing here links CoreMotion by name:
// the class is still looked up with NSClassFromString, so the mod carries on without it.
#import <CoreMotion/CoreMotion.h>
