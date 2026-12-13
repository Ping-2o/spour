// Draws a lock screen style's display list (the JSON SGLSEngine gets back from the JavaScript engine)
// into a Core Graphics context: shapes, text, gradients, the cover and the transforms between them.
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@class SGLSFonts;

// One drawing target: the context, its size in points and pixels, and the unit a style measures in
// (one percent of the width, the CSS engine's cqw).
typedef struct {
    CGContextRef context;
    void *owner;
    NSUInteger width;
    NSUInteger height;
    NSUInteger generation;
    double scale;
    double unit;
} SGLSLayer;

@interface SGLSPainter : NSObject
- (instancetype)initWithCover:(CGImageRef)cover fonts:(SGLSFonts *)fonts width:(NSUInteger)width height:(NSUInteger)height scale:(double)scale;
@property (nonatomic, readonly) double unit;

// The layer for the whole canvas, and one for a rectangle in it.
- (SGLSLayer)fullLayer;
- (SGLSLayer)boundedLayer:(CGRect)rect;
// Runs `draw` on `layer` with the layer's transform in place.
- (void)on:(SGLSLayer)layer draw:(void (^)(SGLSLayer layer))draw;

// The display list, item by item.
- (void)items:(NSArray *)items on:(SGLSLayer)layer;
- (void)layers:(NSArray *)layers on:(SGLSLayer)layer;
- (void)fill:(NSDictionary *)fill on:(SGLSLayer)layer;
- (void)stroke:(NSDictionary *)stroke on:(SGLSLayer)layer;
- (void)border:(NSDictionary *)border on:(SGLSLayer)layer;
- (void)boxShadow:(NSDictionary *)shadow on:(SGLSLayer)layer;
- (void)text:(NSDictionary *)text on:(SGLSLayer)layer plain:(BOOL)plain;
- (void)group:(NSDictionary *)group on:(SGLSLayer)layer;
- (void)clip:(NSDictionary *)shape on:(SGLSLayer)layer evenOdd:(BOOL)evenOdd;
- (void)filters:(NSArray *)filters on:(SGLSLayer)layer;
- (void)composite:(SGLSLayer)from onto:(SGLSLayer)into alpha:(double)alpha blend:(int)blend;
- (void)backdrop:(SGLSLayer)from into:(SGLSLayer)into;
- (CGGradientRef)gradientOf:(NSDictionary *)layer CF_RETURNS_RETAINED;
- (void)tile:(NSDictionary *)layer rect:(CGRect)rect context:(CGContextRef)context;
- (void)drawText:(id)text at:(CGPoint)at color:(CGColorRef)color stroke:(BOOL)stroke on:(SGLSLayer)layer;
@end
