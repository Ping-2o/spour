// The lyrics the Visualizer draws: the song's lines, the window of them around the one being sung,
// and the texture a shader samples. The lines come from the mod's lyrics engine (Shared/Lyrics),
// so the Visualizer shows the same lines as the player's lyrics page; this class only picks the
// window and draws it.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import "VisualizerView.h"

#define SGVisualizerMaxLines 4
#define SGVisualizerMaxWords 96

// One word's place in the window: its start and end in seconds.
typedef struct { float start, end; } SGVisualizerWordTime;

// A line laid out for the shader: its text, and for each of its words the character range in that
// text and when the word is sung. The fixed arrays are the binary's own shape.
@interface SGVisualizerLyricLine : NSObject {
@public
    NSRange ranges[24];
    float starts[24];
    float ends[24];
}
@property (nonatomic, copy) NSString *text;
@property (nonatomic) NSUInteger count;
@property (nonatomic) float start, end;
@end

// One laid-out window: which line it is centred on, the generation that laid it, its texture, the
// lines in it and the words. The binary keeps lines and words as fixed C arrays inside the window;
// here the lines are objects and the words a fixed array, which ARC can carry.
@interface SGVisualizerLyricWindow : NSObject {
@public
    SGVisualizerWordTime words[SGVisualizerMaxWords];
}
@property (nonatomic) NSInteger index;
@property (nonatomic) NSUInteger generation;
@property (nonatomic, strong) id<MTLTexture> texture;
@property (nonatomic, copy) NSArray<SGVisualizerLyricLine *> *lines;
@end

@interface SGVisualizerLyrics : NSObject
@property (nonatomic, copy) NSString *track;
@property (nonatomic) BOOL demo;
- (instancetype)initWithDevice:(id<MTLDevice>)device;
- (void)shiftChanged;
- (void)setTrack:(NSString *)track;
- (void)setDemo:(BOOL)demo;
- (void)linesChanged:(NSNotification *)notification;
- (void)loadLines;
// The index of the line being sung at `time` seconds, -1 before the first.
- (NSInteger)lineAt:(float)time;
- (void)layOut:(NSInteger)index;
- (void)fill:(const SGVisualizerFrame *)frame;
- (void)show:(SGVisualizerLyricWindow *)window frame:(const SGVisualizerFrame *)frame;
// The time wrapped into the loop, when a loop is set.
- (float)repeatAt:(float)time;
- (BOOL)singing:(const SGVisualizerFrame *)frame;
// The middle of the line being sung, for a shader that centres on it.
- (double)middle;
- (SGVisualizerLyricWindow *)step:(const SGVisualizerFrame *)frame dt:(double)dt hidden:(BOOL)hidden;
@end
