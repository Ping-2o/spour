// The text a shader draws: one row per text the shader's manifest asked for, resolved from a pattern
// with the track's values in it, drawn with Core Text into one texture. The shader samples that
// texture; this class owns the CPU side and leaves Metal's upload to fill:.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <UIKit/UIKit.h>
#import "ShaderParts.h"
#import "VisualizerView.h"

// What the labels know about the track, the way the binary's inputs struct is filled. Strings are
// UTF-8; a missing one is NULL.
typedef struct {
    const char *title, *artist, *album, *context, *lines;
    long long elapsed, remaining, duration, progress, bpm, key, lyric, minute;
} SGVisualizerInputs;

@interface SGVisualizerLabelRow : NSObject
@property (nonatomic, strong) SGShaderText *text;
@property (nonatomic, copy) NSArray<NSString *> *tokens;
@property (nonatomic, copy) NSString *shown;
@property (nonatomic) double width;
@property (nonatomic) NSUInteger chars;
@property (nonatomic) BOOL drawn, fontWaits;
@property (nonatomic, strong) UIFont *font;
@end

@interface SGVisualizerLabels : NSObject
@property (nonatomic, readonly) id<MTLTexture> texture;
@property (nonatomic, copy) NSArray<SGVisualizerLabelRow *> *rows;
@property (nonatomic, copy) NSString *context;
@property (nonatomic, copy) NSString *track;
- (instancetype)initWithDevice:(id<MTLDevice>)device texts:(NSArray<SGShaderText *> *)texts;
// The font a text asks for: its family when the system has it, the system font otherwise.
- (UIFont *)fontFor:(SGShaderText *)text;
// The system font of a size, rounded to the nearest real size.
- (UIFont *)systemFont:(double)size;
// The rows follow the lyrics: a text whose identifier is the lyric line shows it.
- (void)followLines;
- (void)inputs:(const SGVisualizerInputs *)inputs frame:(const SGVisualizerFrame *)frame;
// The pattern with its tokens replaced: {title}, {artist}, {album}, {context}, {lines}, {elapsed},
// {remaining}, {duration}, {progress}, {bpm}, {key}, {lyric}, {minute}, {time}, {date}. The token
// syntax is the mod's own; Chroma's patterns are in its shader files.
- (NSString *)resolve:(NSString *)pattern frame:(const SGVisualizerFrame *)frame;
- (NSString *)value:(NSInteger)token frame:(const SGVisualizerFrame *)frame lyric:(NSInteger)lyric;
- (void)draw:(NSString *)string font:(UIFont *)font;
// The texture is uploaded with replaceRegion on the CPU, so there is nothing to encode; the method
// is here for the shader store's GPU path.
- (void)encodeUploads:(id<MTLCommandBuffer>)buffer;
- (void)fill:(const SGVisualizerFrame *)frame pixelsPerPoint:(float)scale;
@end
