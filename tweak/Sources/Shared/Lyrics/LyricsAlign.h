// The alignment front end's data: a line split into words with their surfaces and readings, a
// reading split into segments, the pieces a line aligns as, and the lines it aligns with the
// confidence it came back with. The model that does the aligning (SGAFront, SGATables, SGAlignModel
// and SGAlignTrack) needs the alignment model's files, which the mod does not ship, so it is not
// here; these are the pieces it hands around.
#import <Foundation/Foundation.h>

// One word of the front end: its dictionary form, the surface as written, whether it joins the word
// before it, and its model tokens.
@interface SGAWord : NSObject
@property (nonatomic, copy) NSString *form, *surface;
@property (nonatomic) BOOL joined;
@property (nonatomic, copy) NSData *tokens;
@end

// One segment of a reading: the original text, its hiragana reading, and the range it covers.
@interface SGASeg : NSObject
@property (nonatomic, copy) NSString *orig, *hira;
@property (nonatomic) long start, end;
@end

// A line to align: its text and when it is sung.
@interface SGAlignLine : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic) double start, end;
@end

// A piece of a line as it is aligned: the text, its form, its span, whether it joins the piece
// before it, and the syllables it was split into.
@interface SGAlignPiece : NSObject
@property (nonatomic, copy) NSString *text, *form;
@property (nonatomic) double start, end;
@property (nonatomic) BOOL joined;
@property (nonatomic, copy) NSArray *syllables;
@end

// A line the model aligned: its place, its span, how sure the model was, whether it is kept and
// whether it was placed, and its aligned words.
@interface SGAlignedLine : NSObject
@property (nonatomic) NSInteger index;
@property (nonatomic) double start, end, confidence;
@property (nonatomic) BOOL keep, placed;
@property (nonatomic, copy) NSArray *words;
@end
