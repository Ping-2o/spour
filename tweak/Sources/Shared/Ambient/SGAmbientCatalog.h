// A scene and a sound as the ambient catalog describes them: the library hands these out, the mixer
// lists them and the engine plays a scene's sounds at the volumes the scene gives.
//
// A sound is a looping bed (a file of its own) plus one-shot events (thunder, a bird, a page turning),
// fired at eventRate per second out of the voices. A generated sound has no bed: the engine makes its
// noise (white, brown). A scene is a set of sounds with a volume each, a line under its name, and the
// picture the stage falls back to when Metal cannot draw.
//
// Threading: immutable once built; safe anywhere.
#import <Foundation/Foundation.h>
#import "Shared/Ambient/SGAmbientFiles.h"

@interface SGAmbientCatalogSound : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *name;
@property (nonatomic) BOOL plus;          // comes with Plus
@property (nonatomic) BOOL generated;     // made by the engine, no bed
@property (nonatomic) float gain;         // the bed's own gain
@property (nonatomic) float eventRate;    // events a second, 0 for none
@property (nonatomic, strong) SGAmbientFile *bed;
@property (nonatomic) NSUInteger frames;
@property (nonatomic, copy) NSArray<NSDictionary *> *events;   // {file, at, gain}
// The bed and every event's file, once each.
@property (nonatomic, readonly) NSArray<SGAmbientFile *> *files;
@end

@interface SGAmbientCatalogScene : NSObject
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *glyph;   // an SF Symbol
@property (nonatomic, copy) NSString *line;    // the subtitle in the list
@property (nonatomic) BOOL plus;
@property (nonatomic, strong) SGAmbientFile *plate;   // the stage's picture
@property (nonatomic, copy) NSDictionary<NSString *, NSNumber *> *volumes;   // sound id -> 0...1
@end
