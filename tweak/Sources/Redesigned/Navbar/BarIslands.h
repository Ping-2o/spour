// The glass under the bar's islands: one pane per island (and one for the capsule), kept in step
// with the plan so a row with two islands reads as two shapes rather than one long pill. Ported
// from Chroma's SGRBarIslands (01-core-dylib-members.md).
#import <UIKit/UIKit.h>
#import "Bar.h"

// What the islands last showed: each piece's frame, whether it is on or leaving, and how many tabs
// it holds; plus the capsule's own piece.
typedef struct {
    struct { BOOL on; BOOL leaving; CGRect frame; unsigned int tabs; } pieces[SGRBarMaxIslands];
    BOOL capsule;
    BOOL capsuleInRow;
    CGRect capsuleFrame;
} SGRBarIslandScene;

// How each island gets from where it was to where it goes: its role in the row, which island and
// piece it is, and the two frames it crosses between.
typedef struct {
    unsigned char role[SGRBarMaxIslands];
    signed char island[SGRBarMaxIslands];
    signed char pieceOfIsland[SGRBarMaxIslands];
    CGRect from[SGRBarMaxIslands];
    CGRect to[SGRBarMaxIslands];
    BOOL hosted[SGRBarMaxIslands];
    BOOL taken[SGRBarMaxIslands];
} SGRBarIslandMorph;

@interface SGRBarIslands : NSObject
// `host` gets the boxes; `effect` is their glass (nil asks for the usual one).
- (instancetype)initIn:(UIView *)host effect:(UIVisualEffect *)effect;
- (void)setEffect:(UIVisualEffect *)effect animated:(BOOL)animated;
- (void)addBoxesTo:(UIView *)host;
// Puts piece `piece` at `frame` (in the host's coordinates), making it if it is not there.
- (void)put:(NSInteger)piece at:(CGRect)frame;
- (const SGRBarIslandMorph *)applyPlan:(const SGRBarPlan *)plan islandTabs:(const unsigned int *)islandTabs travel:(BOOL)travel;
// Takes a piece away; it fades out and its box is reused.
- (void)vacate:(NSInteger)piece;
- (void)settle;
- (UIView *)pieceOfIsland:(NSInteger)island;
- (UIView *)boxOfIsland:(NSInteger)island;
- (UIView *)boxOfPiece:(NSInteger)piece;
// How many pieces are on (and how many are still fading), for a caller that has to wait. `pieces`
// and `fading` are C arrays of six, as in Chroma's encoding; `pieces` holds unretained pointers.
- (NSInteger)shown:(id __unsafe_unretained *)pieces fading:(BOOL *)fading;
@end
