// Audio presets: the effects that are on, with their values and the files they use, kept under a name.
// The built-in ones, the equalizer's own presets, and the ones saved here or got from the community. A
// preset is a dictionary, as it is written to audio-presets-mine.json:
//
//     id, name, author, likes, official, community, saved
//     values   the keys the effects read (AudioEffects.h), switches included
//     files    a file effect's key -> the file's name in its library
//
// The headphone corrections are AutoEq's GraphicEQ files kept in Headphones/, and an output's preset is
// the preset an output plays while it is connected, kept as JSON under SGKeyDSPOutputPresets.
#import <Foundation/Foundation.h>
#import "AudioEffects.h"

typedef NS_ENUM(NSInteger, SGDSPPresetKind) {
    SGDSPPresetKindCurated,    // the ones that come with the mod
    SGDSPPresetKindMine,       // saved here, or got from the community
    SGDSPPresetKindCommunity,  // published by other users, kept once got
};

// A group of presets in the store: the library's, mine, the community's.
@interface SGDSPStorePart : NSObject
@property (nonatomic) SGDSPPresetKind kind;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSArray<NSDictionary *> *presets;
@end

#pragma mark - reading one

NSString *SGDSPPresetID(NSDictionary *preset);
NSString *SGDSPPresetName(NSDictionary *preset);
NSString *SGDSPPresetAuthor(NSDictionary *preset);
NSInteger SGDSPPresetLikes(NSDictionary *preset);
BOOL SGDSPPresetIsOfficial(NSDictionary *preset);
BOOL SGDSPPresetIsCommunity(NSDictionary *preset);
// "3 effects", "Equalizer", "No effects on", and the names of what it turns on.
NSString *SGDSPPresetSummary(NSDictionary *preset);
NSString *SGDSPPresetEffectsText(NSDictionary *preset);
// The equalizer's 15 gains in it, or zeros, for the tile's little curve.
NSArray<NSNumber *> *SGDSPPresetGains(NSDictionary *preset);

#pragma mark - the lists

// The parts of the store matching `query` (nil or empty: all), empty parts left out.
NSArray<SGDSPStorePart *> *SGDSPPresetParts(NSString *query);
NSArray<NSDictionary *> *SGDSPMyPresets(void);
NSDictionary *SGDSPPresetWithID(NSString *identifier);
// The preset whose equalizer gains and effects match what is set now, nil when none does.
NSDictionary *SGDSPMatchingPreset(void);

#pragma mark - using one

// The effects as they are now, under `name`, not saved yet.
NSDictionary *SGDSPCurrentPreset(NSString *name);
// Every effect off, then the preset's on with its values, its files required to be in the library.
// Answers NO and says why in `error` when it could not.
BOOL SGDSPApplyPreset(NSDictionary *preset, NSString **error);
// The preset, with a new id if it has none, written to audio-presets-mine.json.
void SGDSPSavePreset(NSDictionary *preset);
void SGDSPDeletePreset(NSString *identifier);
void SGDSPUpdatePreset(NSString *identifier, NSDictionary *changes);
void SGDSPTogglePresetLike(NSString *identifier);

#pragma mark - headphones

// AutoEq's corrections in the Headphones library: name, measuredBy and text.
NSArray<NSDictionary *> *SGDSPHeadphoneCorrections(void);
// The chosen model's name, as the Graphic EQ row shows it.
NSString *SGDSPHeadphoneChosen(void);
// Sets the Graphic EQ to the correction and turns it on.
BOOL SGDSPChooseHeadphone(NSDictionary *correction);

#pragma mark - per output

// The outputs Spotify is on now ("iPhone", "AirPods Pro"), the current one first.
NSArray<NSString *> *SGDSPOutputNames(void);
NSString *SGDSPCurrentOutputName(void);
NSString *SGDSPPresetIDForOutput(NSString *output);
void SGDSPAssignPreset(NSString *identifier, NSString *output);
// A route change: the new output's preset, if it has one, or the effects put back as they were before
// the last output's. Main thread.
void SGDSPFollowOutput(void);
