// Audio presets (SGDSPPresets.h): what a preset holds, the files they are kept in, and applying one to the
// effects. The effects themselves are the engine's; a preset only writes their keys and then asks the
// engine to read them, so nothing here touches the audio.
#import <AVFAudio/AVFAudio.h>
#import "Core/SGCore.h"
#import "AudioEffectsApply.h"
#import "SGDSPPresets.h"

static NSString *const kMineFile = @"audio-presets-mine.json";

@implementation SGDSPStorePart
@end

#pragma mark - the effects and their keys

// One row per effect: its switch, the name a preset's summary shows, and every key its values are in.
static NSArray<NSDictionary *> *effectTable(void) {
    static NSArray<NSDictionary *> *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = @[
            @{@"switch": SGKeyDSPCompander, @"name": @"Compander", @"values": @[SGKeyDSPCompanderGains, SGKeyDSPCompanderTime]},
            @{@"switch": SGKeyDSPBass, @"name": @"Bass boost", @"values": @[SGKeyDSPBassGain]},
            @{@"switch": SGKeyDSPEqualizer, @"name": @"Equalizer", @"values": @[SGKeyDSPEqualizerGains]},
            @{@"switch": SGKeyDSPGraphicEq, @"name": @"Graphic EQ", @"values": @[SGKeyDSPGraphicEqNodes]},
            @{@"switch": SGKeyDSPConvolver, @"name": @"Convolver", @"values": @[SGKeyDSPConvolverFile, SGKeyDSPConvolverMode]},
            @{@"switch": SGKeyDSPDDC, @"name": @"ViPER DDC", @"values": @[SGKeyDSPDDCFile]},
            @{@"switch": SGKeyDSPLiveprog, @"name": @"Liveprog", @"values": @[SGKeyDSPLiveprogFile]},
            @{@"switch": SGKeyDSPReverb, @"name": @"Reverb", @"values": @[SGKeyDSPReverbPreset, SGKeyDSPReverbAmount]},
            @{@"switch": SGKeyDSPStereoWide, @"name": @"Stereo widening", @"values": @[SGKeyDSPStereoWideLevel]},
            @{@"switch": SGKeyDSPCrossfeed, @"name": @"Crossfeed", @"values": @[SGKeyDSPCrossfeedMode]},
            @{@"switch": SGKeyDSPTube, @"name": @"Analog modelling", @"values": @[SGKeyDSPTubeDrive]},
        ];
    });
    return table;
}

static NSArray<NSString *> *effectSwitches(void) {
    NSMutableArray<NSString *> *switches = [NSMutableArray array];
    for (NSDictionary *effect in effectTable()) [switches addObject:effect[@"switch"]];
    return switches;
}

static BOOL isSwitchKey(NSString *key) {
    return [effectSwitches() containsObject:key];
}

static SGDSPFileKind kindForKey(NSString *key) {
    if ([key isEqualToString:SGKeyDSPConvolverFile]) return SGDSPFileImpulseResponse;
    return [key isEqualToString:SGKeyDSPDDCFile] ? SGDSPFileDDC : SGDSPFileLiveprog;
}

#pragma mark - the store's files

static NSString *presetDirectory(void) {
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *directory = [documents stringByAppendingPathComponent:@"spoti.pw/Audio effects/Presets"];
    [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    return directory;
}

static NSString *headphoneDirectory(void) {
    NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES).firstObject;
    NSString *directory = [documents stringByAppendingPathComponent:@"spoti.pw/Audio effects/Headphones"];
    [NSFileManager.defaultManager createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    return directory;
}

// Saved here, got from the community, and the effects of an output's preset: one file, as Chroma keeps it.
static NSArray<NSDictionary *> *storedPresets(void) {
    NSData *data = [NSData dataWithContentsOfFile:[presetDirectory() stringByAppendingPathComponent:kMineFile]];
    id list = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    return [list isKindOfClass:NSArray.class] ? list : @[];
}

static void writeStoredPresets(NSArray<NSDictionary *> *presets) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:presets options:NSJSONWritingPrettyPrinted error:nil];
    [data writeToFile:[presetDirectory() stringByAppendingPathComponent:kMineFile] atomically:YES];
}

#pragma mark - the built-in library

// The equalizer's own presets, as presets of the library, and a few that show what the effects do together.
static NSArray<NSDictionary *> *curatedPresets(void) {
    static NSArray<NSDictionary *> *curated;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray<NSDictionary *> *list = [NSMutableArray array];
        NSArray<NSString *> *names = SGDSPEqualizerPresetNames();
        for (NSUInteger i = 0; i < names.count; i++) {
            NSArray<NSNumber *> *gains = SGDSPEqualizerPreset((NSInteger)i);
            NSMutableArray<NSString *> *text = [NSMutableArray array];
            for (NSNumber *gain in gains) [text addObject:[NSString stringWithFormat:@"%.2f", gain.doubleValue]];
            [list addObject:@{
                @"id": [@"builtin.eq." stringByAppendingString:names[i].lowercaseString],
                @"name": names[i],
                @"author": @"spoti.pw",
                @"official": @YES,
                @"likes": @0,
                @"values": @{SGKeyDSPEqualizer: @YES, SGKeyDSPEqualizerGains: [text componentsJoinedByString:@";"]},
            }];
        }
        NSArray<NSDictionary *> *extras = @[
            @{@"id": @"builtin.even", @"name": @"Evens out", @"likes": @0,
              @"values": @{SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @"0.80;0.60;0.40;0.30;0.20;0.20;0.10", SGKeyDSPCompanderTime: @0.25}},
            @{@"id": @"builtin.lively", @"name": @"Livens up", @"likes": @0,
              @"values": @{SGKeyDSPCompander: @YES, SGKeyDSPCompanderGains: @"-0.60;-0.45;-0.30;-0.20;-0.15;-0.10;-0.10", SGKeyDSPCompanderTime: @0.12}},
            @{@"id": @"builtin.low", @"name": @"Low end", @"likes": @0,
              @"values": @{SGKeyDSPBass: @YES, SGKeyDSPBassGain: @9}},
            @{@"id": @"builtin.room", @"name": @"Room", @"likes": @0,
              @"values": @{SGKeyDSPReverb: @YES, SGKeyDSPReverbPreset: @2, SGKeyDSPReverbAmount: @35}},
            @{@"id": @"builtin.headphones", @"name": @"Headphones", @"likes": @0,
              @"values": @{SGKeyDSPCrossfeed: @YES, SGKeyDSPCrossfeedMode: @2}},
        ];
        for (NSDictionary *extra in extras) {
            NSMutableDictionary *preset = [extra mutableCopy];
            preset[@"official"] = @YES;
            preset[@"author"] = @"spoti.pw";
            [list addObject:preset];
        }
        curated = list;
    });
    return curated;
}

#pragma mark - reading one

NSString *SGDSPPresetID(NSDictionary *preset) {
    NSString *identifier = preset[@"id"];
    return [identifier isKindOfClass:NSString.class] ? identifier : @"";
}

NSString *SGDSPPresetName(NSDictionary *preset) {
    NSString *name = preset[@"name"];
    return [name isKindOfClass:NSString.class] && name.length ? name : @"Untitled";
}

NSString *SGDSPPresetAuthor(NSDictionary *preset) {
    NSString *author = preset[@"author"];
    return [author isKindOfClass:NSString.class] ? author : @"";
}

NSInteger SGDSPPresetLikes(NSDictionary *preset) {
    id likes = preset[@"likes"];
    return [likes isKindOfClass:NSNumber.class] ? [likes integerValue] : 0;
}

BOOL SGDSPPresetIsOfficial(NSDictionary *preset) {
    return [preset[@"official"] boolValue];
}

BOOL SGDSPPresetIsCommunity(NSDictionary *preset) {
    return [preset[@"community"] boolValue];
}

static NSDictionary *valuesOf(NSDictionary *preset) {
    NSDictionary *values = preset[@"values"];
    return [values isKindOfClass:NSDictionary.class] ? values : @{};
}

NSString *SGDSPPresetEffectsText(NSDictionary *preset) {
    NSDictionary *values = valuesOf(preset);
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSDictionary *effect in effectTable()) {
        if ([values[effect[@"switch"]] boolValue]) [names addObject:effect[@"name"]];
    }
    return names.count ? [names componentsJoinedByString:@", "] : @"No effects on";
}

NSString *SGDSPPresetSummary(NSDictionary *preset) {
    NSInteger count = 0;
    for (NSString *key in effectSwitches()) count += [valuesOf(preset)[key] boolValue] ? 1 : 0;
    if (!count) return @"No effects on";
    return count == 1 ? SGDSPPresetEffectsText(preset)
                      : [NSString stringWithFormat:@"%ld effects", (long)count];
}

NSArray<NSNumber *> *SGDSPPresetGains(NSDictionary *preset) {
    NSString *text = valuesOf(preset)[SGKeyDSPEqualizerGains];
    NSMutableArray<NSNumber *> *gains = [NSMutableArray array];
    NSArray<NSString *> *parts = [text isKindOfClass:NSString.class] ? [text componentsSeparatedByString:@";"] : @[];
    for (NSInteger i = 0; i < 15; i++) [gains addObject:@(i < (NSInteger)parts.count ? parts[(NSUInteger)i].doubleValue : 0)];
    return gains;
}

#pragma mark - the lists

NSArray<NSDictionary *> *SGDSPMyPresets(void) {
    NSMutableArray<NSDictionary *> *mine = [NSMutableArray array];
    for (NSDictionary *preset in storedPresets()) if (!SGDSPPresetIsOfficial(preset)) [mine addObject:preset];
    return mine;
}

static BOOL matches(NSDictionary *preset, NSString *query) {
    if (!query.length) return YES;
    NSString *text = [NSString stringWithFormat:@"%@ %@ %@", SGDSPPresetName(preset), SGDSPPresetAuthor(preset), SGDSPPresetEffectsText(preset)];
    return [text rangeOfString:query options:NSCaseInsensitiveSearch].location != NSNotFound;
}

NSArray<SGDSPStorePart *> *SGDSPPresetParts(NSString *query) {
    NSMutableArray<NSDictionary *> *curated = [NSMutableArray array], *mine = [NSMutableArray array], *community = [NSMutableArray array];
    for (NSDictionary *preset in curatedPresets()) if (matches(preset, query)) [curated addObject:preset];
    for (NSDictionary *preset in storedPresets()) {
        if (!matches(preset, query)) continue;
        if (SGDSPPresetIsCommunity(preset)) [community addObject:preset];
        else [mine addObject:preset];
    }
    NSMutableArray<SGDSPStorePart *> *parts = [NSMutableArray array];
    NSArray<NSArray *> *groups = @[@[@"Equalizer presets", curated], @[@"My presets", mine], @[@"From the community", community]];
    NSArray<NSNumber *> *kinds = @[@(SGDSPPresetKindCurated), @(SGDSPPresetKindMine), @(SGDSPPresetKindCommunity)];
    for (NSUInteger i = 0; i < groups.count; i++) {
        if (![groups[i][1] count]) continue;
        SGDSPStorePart *part = [SGDSPStorePart new];
        part.kind = (SGDSPPresetKind)kinds[i].integerValue;
        part.title = groups[i][0];
        part.presets = groups[i][1];
        [parts addObject:part];
    }
    return parts;
}

NSDictionary *SGDSPPresetWithID(NSString *identifier) {
    if (!identifier.length) return nil;
    for (NSDictionary *preset in curatedPresets()) if ([SGDSPPresetID(preset) isEqualToString:identifier]) return preset;
    for (NSDictionary *preset in storedPresets()) if ([SGDSPPresetID(preset) isEqualToString:identifier]) return preset;
    return nil;
}

#pragma mark - using one

NSDictionary *SGDSPCurrentPreset(NSString *name) {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    NSMutableDictionary *files = [NSMutableDictionary dictionary];
    for (NSDictionary *effect in effectTable()) {
        NSString *toggle = effect[@"switch"];
        if (!SGDSPSwitch(toggle)) continue;
        values[toggle] = @YES;
        for (NSString *key in effect[@"values"]) {
            if ([key isEqualToString:SGKeyDSPConvolverFile] || [key isEqualToString:SGKeyDSPDDCFile] || [key isEqualToString:SGKeyDSPLiveprogFile]) {
                values[key] = SGDSPString(key);
                if ([SGDSPString(key) length]) files[key] = SGDSPString(key);
            } else if ([key isEqualToString:SGKeyDSPEqualizerGains] || [key isEqualToString:SGKeyDSPCompanderGains] || [key isEqualToString:SGKeyDSPGraphicEqNodes]) {
                values[key] = SGDSPString(key);
            } else if (isSwitchKey(key)) {
                values[key] = @(SGDSPSwitch(key));
            } else {
                values[key] = @(SGDSPNumber(key));
            }
        }
    }
    return @{@"id": NSUUID.UUID.UUIDString, @"name": name.length ? name : @"Preset", @"author": @"",
             @"likes": @0, @"saved": @(NSDate.date.timeIntervalSince1970), @"values": values, @"files": files};
}

// Whether the effects as they are now are exactly the preset's.
static BOOL sameAsCurrent(NSDictionary *preset) {
    NSDictionary *current = valuesOf(SGDSPCurrentPreset(@""));
    NSDictionary *values = valuesOf(preset);
    for (NSString *key in effectSwitches()) {
        if ([current[key] boolValue] != [values[key] boolValue]) return NO;
    }
    for (NSString *key in values) {
        if (isSwitchKey(key)) continue;
        id now = current[key] ?: @0;
        id wanted = values[key] ?: @0;
        if ([wanted isKindOfClass:NSString.class]) {
            if (![[now description] isEqualToString:wanted]) return NO;
        } else if (fabs([now doubleValue] - [wanted doubleValue]) > 0.006) {
            return NO;
        }
    }
    return YES;
}

NSDictionary *SGDSPMatchingPreset(void) {
    for (NSDictionary *preset in curatedPresets()) if (sameAsCurrent(preset)) return preset;
    for (NSDictionary *preset in storedPresets()) if (sameAsCurrent(preset)) return preset;
    return nil;
}

BOOL SGDSPApplyPreset(NSDictionary *preset, NSString **error) {
    if (!preset) {
        if (error) *error = @"This preset can't be read.";
        return NO;
    }
    NSDictionary *files = preset[@"files"];
    if ([files isKindOfClass:NSDictionary.class]) {
        for (NSString *key in files) {
            NSString *name = files[key];
            if (!name.length) continue;
            if (![SGDSPLibraryFiles(kindForKey(key)) containsObject:name]) {
                if (error) *error = [NSString stringWithFormat:@"%@ is not in the library any more", name];
                return NO;
            }
        }
    }
    for (NSString *effect in effectSwitches()) SGDSPSetSwitch(effect, NO);
    SGDSPSetSwitch(SGKeyDSP, YES);
    NSDictionary *values = valuesOf(preset);
    for (NSString *key in values) {
        if (isSwitchKey(key)) continue;
        id value = values[key];
        if ([value isKindOfClass:NSNumber.class]) SGDSPSetNumber(key, [value doubleValue]);
        else SGDSPSetString(key, [value description]);
    }
    for (NSString *effect in effectSwitches()) if ([values[effect] boolValue]) SGDSPSetSwitch(effect, YES);
    SGDSPSetString(SGKeyDSPPreset, SGDSPPresetID(preset));
    SGDSPApply(SGKeyDSP);
    return YES;
}

void SGDSPSavePreset(NSDictionary *preset) {
    if (!preset) return;
    NSMutableDictionary *saved = [preset mutableCopy];
    if (!SGDSPPresetID(saved).length) saved[@"id"] = NSUUID.UUID.UUIDString;
    saved[@"saved"] = @(NSDate.date.timeIntervalSince1970);
    NSMutableArray<NSDictionary *> *list = [storedPresets() mutableCopy];
    NSInteger at = -1;
    for (NSUInteger i = 0; i < list.count; i++) if ([SGDSPPresetID(list[i]) isEqualToString:SGDSPPresetID(saved)]) at = (NSInteger)i;
    if (at >= 0) list[(NSUInteger)at] = saved; else [list addObject:saved];
    writeStoredPresets(list);
    SGDSPSetString(SGKeyDSPPreset, SGDSPPresetID(saved));
}

void SGDSPDeletePreset(NSString *identifier) {
    NSMutableArray<NSDictionary *> *list = [storedPresets() mutableCopy];
    for (NSUInteger i = 0; i < list.count; i++) {
        if (![SGDSPPresetID(list[i]) isEqualToString:identifier]) continue;
        [list removeObjectAtIndex:i];
        break;
    }
    writeStoredPresets(list);
    if ([SGDSPString(SGKeyDSPPreset) isEqualToString:identifier]) SGDSPSetString(SGKeyDSPPreset, @"");
}

void SGDSPUpdatePreset(NSString *identifier, NSDictionary *changes) {
    NSMutableArray<NSDictionary *> *list = [storedPresets() mutableCopy];
    for (NSUInteger i = 0; i < list.count; i++) {
        if (![SGDSPPresetID(list[i]) isEqualToString:identifier]) continue;
        NSMutableDictionary *preset = [list[i] mutableCopy];
        [preset addEntriesFromDictionary:changes];
        preset[@"id"] = identifier;
        list[i] = preset;
        break;
    }
    writeStoredPresets(list);
}

void SGDSPTogglePresetLike(NSString *identifier) {
    NSMutableArray<NSDictionary *> *list = [storedPresets() mutableCopy];
    for (NSUInteger i = 0; i < list.count; i++) {
        if (![SGDSPPresetID(list[i]) isEqualToString:identifier]) continue;
        NSMutableDictionary *preset = [list[i] mutableCopy];
        BOOL liked = [preset[@"liked"] boolValue];
        preset[@"liked"] = @(!liked);
        preset[@"likes"] = @(MAX(0, SGDSPPresetLikes(preset) + (liked ? -1 : 1)));
        list[i] = preset;
        break;
    }
    writeStoredPresets(list);
}

#pragma mark - headphones

NSArray<NSDictionary *> *SGDSPHeadphoneCorrections(void) {
    NSMutableArray<NSDictionary *> *corrections = [NSMutableArray array];
    NSString *directory = headphoneDirectory();
    for (NSString *name in [[NSFileManager.defaultManager contentsOfDirectoryAtPath:directory error:nil] sortedArrayUsingSelector:@selector(localizedStandardCompare:)]) {
        if ([name hasPrefix:@"."]) continue;
        NSString *path = [directory stringByAppendingPathComponent:name];
        NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
        if (!text.length) continue;
        NSString *measuredBy = @"";
        for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
            if ([line hasPrefix:@"#"]) { measuredBy = [[line substringFromIndex:1] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet]; break; }
            if (line.length) break;
        }
        [corrections addObject:@{@"name": name.stringByDeletingPathExtension, @"measuredBy": measuredBy, @"text": text, @"path": path}];
    }
    return corrections;
}

NSString *SGDSPHeadphoneChosen(void) {
    NSString *name = SGDSPString(SGKeyDSPHeadphone);
    return name.length ? name : @"None";
}

BOOL SGDSPChooseHeadphone(NSDictionary *correction) {
    NSString *text = correction[@"text"];
    if (![text.lowercaseString containsString:@"graphiceq:"]) return NO;
    NSCharacterSet *space = NSCharacterSet.whitespaceAndNewlineCharacterSet;
    NSArray<NSString *> *words = [[text componentsSeparatedByCharactersInSet:space] filteredArrayUsingPredicate:[NSPredicate predicateWithFormat:@"length > 0"]];
    NSString *line = [words componentsJoinedByString:@" "];
    SGDSPSetString(SGKeyDSPGraphicEqNodes, line);
    SGDSPSetString(SGKeyDSPHeadphone, correction[@"name"] ?: @"");
    SGDSPSetSwitch(SGKeyDSPGraphicEq, YES);
    SGDSPSetSwitch(SGKeyDSP, YES);
    SGDSPApply(SGKeyDSPGraphicEq);
    return YES;
}

#pragma mark - per output

NSString *SGDSPCurrentOutputName(void) {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    return session.currentRoute.outputs.firstObject.portName ?: @"Unknown output";
}

NSArray<NSString *> *SGDSPOutputNames(void) {
    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithObject:SGDSPCurrentOutputName()];
    for (AVAudioSessionPortDescription *output in AVAudioSession.sharedInstance.currentRoute.outputs) {
        if (output.portName.length && ![names containsObject:output.portName]) [names addObject:output.portName];
    }
    return names;
}

static NSDictionary *outputPresets(void) {
    NSString *text = SGDSPString(SGKeyDSPOutputPresets);
    id json = text.length ? [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil] : nil;
    return [json isKindOfClass:NSDictionary.class] ? json : @{};
}

NSString *SGDSPPresetIDForOutput(NSString *output) {
    id identifier = outputPresets()[output];
    return [identifier isKindOfClass:NSString.class] ? identifier : @"";
}

void SGDSPAssignPreset(NSString *identifier, NSString *output) {
    if (!output.length) return;
    NSMutableDictionary *presets = [outputPresets() mutableCopy];
    if (identifier.length) presets[output] = identifier;
    else [presets removeObjectForKey:output];
    NSData *data = [NSJSONSerialization dataWithJSONObject:presets options:0 error:nil];
    SGDSPSetString(SGKeyDSPOutputPresets, data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"");
}

void SGDSPFollowOutput(void) {
    static NSString *appliedFor;
    static NSDictionary *before;
    static NSString *beforeID;
    NSString *output = SGDSPCurrentOutputName();
    NSString *identifier = SGDSPPresetIDForOutput(output);
    BOOL same = appliedFor.length && [output isEqualToString:appliedFor];
    if (same) {
        // A new preset for the output that is already playing: play it, or put back what it replaced.
        if (identifier.length) {
            NSDictionary *preset = SGDSPPresetWithID(identifier);
            if (preset) SGDSPApplyPreset(preset, NULL);
        } else if (before) {
            SGDSPApplyPreset(before, NULL);
            SGDSPSetString(SGKeyDSPPreset, beforeID ?: @"");
            before = nil;
            beforeID = nil;
        }
        return;
    }
    if (appliedFor.length && before) {
        SGDSPApplyPreset(before, NULL);
        SGDSPSetString(SGKeyDSPPreset, beforeID ?: @"");
    }
    appliedFor = [output copy];
    before = nil;
    beforeID = nil;
    if (!identifier.length) return;
    NSDictionary *preset = SGDSPPresetWithID(identifier);
    if (!preset) return;
    before = SGDSPCurrentPreset(@"Before output");
    beforeID = SGDSPString(SGKeyDSPPreset);
    SGDSPApplyPreset(preset, NULL);
    SGLog(@"dsp: output %@ plays preset %@", output, SGDSPPresetName(preset));
}
