// Loads one of the two AutoMix satellites, the way the core does: probe the private framework, dlopen
// the satellite built for it, find the two C functions, then ask SGAutoMixPlannerMissing() whether
// every SonicKit symbol the satellite weak-links is actually present. A half-present private
// framework is treated as absent, so nothing ever calls into a planner whose types moved.
#import "SGAutoMixLoader.h"
#import "Core/SGCore.h"
#import <dlfcn.h>

typedef char *(*SGAMXPlanFunction)(const char *, const char *, char **);
typedef const char *(*SGAMXMissingFunction)(void);

static SGAMXPlanFunction sgPlan;
static SGAMXMissingFunction sgMissing;
static NSString *sgUnavailable;

static NSString *SGAMXFrameworkPath(NSString *name) {
    return [NSString stringWithFormat:@"/System/Library/PrivateFrameworks/%@.framework", name];
}

static NSString *SGAMXSatellitePath(NSString *name) {
    NSString *dir = [NSBundle mainBundle].privateFrameworksPath;
    return dir ? [dir stringByAppendingPathComponent:name] : [@"@rpath" stringByAppendingPathComponent:name];
}

// Loads <framework> and <satellite>; YES when both are there and every weak symbol resolved.
static BOOL SGAMXLoadPair(NSString *framework, NSString *satellite, NSString **why) {
    NSString *path = SGAMXFrameworkPath(framework);
    if (![[NSFileManager defaultManager] fileExistsAtPath:path]) {
        *why = [NSString stringWithFormat:@"%@: the system has no %@", framework, framework];
        return NO;
    }
    void *frameworkHandle = dlopen(path.UTF8String, RTLD_NOW);
    if (!frameworkHandle) {
        *why = [NSString stringWithFormat:@"dlopen failed: %@ (%s)", framework, dlerror()];
        return NO;
    }
    NSString *satellitePath = SGAMXSatellitePath(satellite);
    void *satelliteHandle = dlopen(satellitePath.UTF8String, RTLD_NOW);
    if (!satelliteHandle) {
        *why = [NSString stringWithFormat:@"dlopen failed: %@ (%s)", satellite, dlerror()];
        dlclose(frameworkHandle);
        return NO;
    }
    SGAMXMissingFunction missing = (SGAMXMissingFunction)dlsym(satelliteHandle, "SGAutoMixPlannerMissing");
    SGAMXPlanFunction plan = (SGAMXPlanFunction)dlsym(satelliteHandle, "SGAutoMixPlan");
    if (!missing || !plan) {
        *why = @"no SGAutoMixPlannerMissing or SGAutoMixPlan";
        dlclose(satelliteHandle);
        dlclose(frameworkHandle);
        return NO;
    }
    const char *lacking = missing();
    if (lacking) {
        *why = [NSString stringWithFormat:@"the system lacks %s", lacking];
        dlclose(satelliteHandle);
        dlclose(frameworkHandle);
        return NO;
    }
    sgMissing = missing;
    sgPlan = plan;
    SGLog(@"AutoMix: loaded %@ over %@", satellite, framework);
    return YES;
}

BOOL SGAutoMixReady(NSString **reason) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSString *why = nil;
        // The iOS 27 layout links _SonicKit_MusicKit; iOS 26 ships the packages framework itself.
        if (!SGAMXLoadPair(@"_SonicKit_MusicKit", @"SpotifyGlassAutoMix.dylib", &why) &&
            !SGAMXLoadPair(@"_SonicKit_MusicKit_Packages", @"SpotifyGlassAutoMix26.dylib", &why)) {
            sgUnavailable = why.length ? why : @"unavailable: no planner";
            SGLog(@"AutoMix: unavailable: %@", sgUnavailable);
        }
    });
    if (sgUnavailable) {
        if (reason) *reason = sgUnavailable;
        return NO;
    }
    return YES;
}

NSString *SGAutoMixPlanString(NSString *fromJSON, NSString *toJSON, NSString **error) {
    if (!SGAutoMixReady(error)) return nil;
    if (!fromJSON.length || !toJSON.length) {
        if (error) *error = @"no analysis";
        return nil;
    }
    char *err = NULL;
    char *out = sgPlan(fromJSON.UTF8String, toJSON.UTF8String, &err);
    if (err) {
        if (error) *error = @(err);
        free(err);
    }
    if (!out) return nil;
    NSString *text = @(out);
    free(out);
    return text;
}

NSDictionary<NSString *, id> *SGAutoMixPlanJSON(NSString *fromJSON, NSString *toJSON, NSString **error) {
    NSString *text = SGAutoMixPlanString(fromJSON, toJSON, error);
    if (!text) return nil;
    NSData *data = [text dataUsingEncoding:NSUTF8StringEncoding];
    id object = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (![object isKindOfClass:NSDictionary.class]) {
        if (error) *error = @"the plan would not decode";
        return nil;
    }
    return object;
}
