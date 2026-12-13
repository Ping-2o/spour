// How the redesign's lyrics are styled: the font and weight, the tracking and case, where the line
// sits and how many lines around it show, how its words are filled and marked, and the colours of the
// sung, unsung, glowing and translated parts. A style is described in JSON by a lyrics shader, so the
// same shader can bring its own look; `layoutKey` is the part of it that changes the layout, so a
// measured song can be kept while only the colours change.
#import <UIKit/UIKit.h>

typedef NS_ENUM(NSInteger, SGRLyricsFill) {
    SGRLyricsFillSolid = 0,
    SGRLyricsFillGradient,
};

typedef NS_ENUM(NSInteger, SGRLyricsMark) {
    SGRLyricsMarkNone = 0,
    SGRLyricsMarkUnderline,
    SGRLyricsMarkBubble,
};

@interface SGRLyricsStyle : NSObject
@property (nonatomic, copy) NSString *identifier, *name, *font;
@property (nonatomic) double weight, tracking, anchor;
@property (nonatomic) BOOL italic, outline;
@property (nonatomic) NSInteger textCase;   // 0 as written, 1 upper, 2 lower
@property (nonatomic) NSInteger align;      // 0 leading, 1 centre, 2 trailing
@property (nonatomic) NSInteger linesBefore, linesAfter;
@property (nonatomic) NSInteger fill;       // SGRLyricsFill
@property (nonatomic) NSInteger mark;       // SGRLyricsMark
@property (nonatomic, copy) NSDictionary *motion;
@property (nonatomic, strong) UIColor *sung, *sungEnd, *unsung, *glow, *translation, *markColor;
// The part of the style a measured song depends on.
@property (nonatomic, copy, readonly) NSString *layoutKey;
// Whether any colour is the accent's, so a shader knows to hand it the accent.
- (BOOL)usesAccent;
- (UIFont *)fontOfSize:(double)size secondary:(BOOL)secondary;
- (NSString *)cased:(NSString *)text;
// A style from a shader's JSON: a dictionary of the properties above, colours as #RRGGBB[AA], an
// {r,g,b,a} dictionary or "accent". nil with `error` filled when it is not a dictionary.
+ (instancetype)styleWithJSON:(id)json error:(NSString **)error;
@end
