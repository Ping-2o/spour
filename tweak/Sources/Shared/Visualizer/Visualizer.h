// The Visualizer's settings and the shader system's own keys: which shader the player draws, the
// values of its parameters, the pictures it may sample, and the favourites, collections and shuffle
// that pick between them. Every key starts with "spotifyglass.visualizer." and is declared here; the
// notifications are posted when one changes, so the view, the picker and the settings page agree
// without reading each other.
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#define SGKeyVisualizer                 @"spotifyglass.visualizer"
#define SGKeyVisualizerShader           @"spotifyglass.visualizer.shader"
#define SGKeyVisualizerShaderID         @"spotifyglass.visualizer.shaderID"
#define SGKeyVisualizerParams           @"spotifyglass.visualizer.params"
#define SGKeyVisualizerLyrics           @"spotifyglass.visualizer.lyrics"
#define SGKeyVisualizerPictures         @"spotifyglass.visualizer.pictures"
#define SGKeyVisualizerCollections      @"spotifyglass.visualizer.collections"
#define SGKeyVisualizerFavourites       @"spotifyglass.visualizer.favourites"
#define SGKeyVisualizerRecent           @"spotifyglass.visualizer.recent"
#define SGKeyVisualizerLastUsed         @"spotifyglass.visualizer.lastUsed"
#define SGKeyVisualizerPins             @"spotifyglass.visualizer.pins"
#define SGKeyVisualizerShuffle          @"spotifyglass.visualizer.shuffle"
#define SGKeyVisualizerShuffleFrom      @"spotifyglass.visualizer.shuffleFrom"
#define SGKeyVisualizerShufflePlayed    @"spotifyglass.visualizer.shufflePlayed"
#define SGKeyVisualizerFavouritesSynced @"spotifyglass.visualizer.favouritesSynced"
#define SGKeyVisualizerShuffleNoRepeat  @"spotifyglass.visualizer.shuffleNoRepeat"
#define SGKeyVisualizerIgnoreHeat       @"spotifyglass.visualizer.ignoreHeat"
// The downloaded shader images, by slot, and the notification that one arrived.
#define SGKeyShaderImages               @"spotifyglass.shader-images"

extern NSNotificationName const SGVisualizerShaderDidChangeNotification;       // .shaderDidChange
extern NSNotificationName const SGVisualizerParamsDidChangeNotification;       // .paramsDidChange
extern NSNotificationName const SGVisualizerShuffleDidChangeNotification;      // .shuffleDidChange
extern NSNotificationName const SGVisualizerCollectionsDidChangeNotification;  // .collectionsDidChange
extern NSNotificationName const SGVisualizerIgnoreHeatDidChangeNotification;   // .ignoreHeatDidChange
extern NSNotificationName const SGShaderImagesDidArriveNotification;           // shaderImages.didArrive

// The selected shader: `.shaderID` names it, `.shader` keeps the source the store handed over. The
// view falls back to the mod's default shader when there is no source.
NSString *SGVisualizerShaderID(void);
void SGSetVisualizerShaderID(NSString *identifier);
NSString *SGVisualizerShaderSource(void);
void SGSetVisualizerShaderSource(NSString *source);

// A shader's parameter values, by parameter identifier. Numbers, switches, colours and choices alike
// are stored as property-list values.
NSDictionary *SGVisualizerParams(void);
id SGVisualizerParam(NSString *identifier, id fallback);
void SGSetVisualizerParam(NSString *identifier, id value);
void SGSetVisualizerParams(NSDictionary *values);

// The lists a shader can be picked from. Each is an array of shader identifiers.
NSArray<NSString *> *SGVisualizerList(NSString *key);
void SGVisualizerSetList(NSString *key, NSArray<NSString *> *list);
void SGVisualizerAddToList(NSString *key, NSString *identifier);
void SGVisualizerRemoveFromList(NSString *key, NSString *identifier);
BOOL SGVisualizerFavourite(NSString *identifier);
void SGVisualizerSetFavourite(NSString *identifier, BOOL favourite);

// The collections are one dictionary under `.collections`: a collection's name to its shaders.
// Chroma's shape is opaque in the dump; this is the mod's, documented here.
NSArray<NSString *> *SGVisualizerCollectionNames(void);
NSArray<NSString *> *SGVisualizerCollectionShaders(NSString *name);
void SGVisualizerCreateCollection(NSString *name);
void SGVisualizerAddToCollection(NSString *name, NSString *identifier);
void SGVisualizerRemoveFromCollection(NSString *name, NSString *identifier);

// The Visualizer's master switch: on unless turned off.
BOOL SGVisualizerOn(void);

// Shuffle picks the shader from the lists, never repeating one until they are all played unless
// `shuffleNoRepeat` is off. `shuffleFrom` is the index into the lists it draws from.
BOOL SGVisualizerShuffle(void);
void SGSetVisualizerShuffle(BOOL on);
BOOL SGVisualizerShuffleNoRepeat(void);
BOOL SGVisualizerIgnoreHeat(void);
// The next shader shuffle picks, or nil when it has nothing to pick from. It records the pick in
// `.shufflePlayed` unless `remember` is NO (a preview should not spend it).
NSString *SGVisualizerShufflePick(BOOL remember);

// The pictures a shader may sample, by slot, as the store described them.
NSDictionary *SGShaderImages(void);
void SGSetShaderImages(NSDictionary *images);
