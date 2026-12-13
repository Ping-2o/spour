// The shell of a game, ported from Chroma: the header with its close button, the playlist's art and
// name and the best score, the start screen, the HUD (round, score, clock), the stage a game lays its
// board in, and the result card with its stats, its medal and Play again / Done.
//
// A game is a subclass overriding the hooks at the bottom: what it makes as a board, how it lays it
// out, when play starts and stops, and what its result card says. The shell owns the run: the deck,
// the score, the round, the clock and the best score kept across runs.
#import <UIKit/UIKit.h>
#import "Shared/Games/SGGames.h"
#import "Redesigned/Games/SGGameKit.h"

@class SGGameMusic;

@interface SGGamePane : UIViewController

- (instancetype)initWithDeck:(SGGameDeck *)deck source:(UIView *)source;

@property (nonatomic, readonly) SGGameDeck *deck;
// The view the pane was opened from, to be closed back to.
@property (nonatomic, weak, readonly) UIView *source;
@property (nonatomic, readonly) UIView *board;
@property (nonatomic) NSInteger score;
@property (nonatomic) NSInteger round;
@property (nonatomic, readonly, getter=isPlaying) BOOL playing;
@property (nonatomic, readonly) NSInteger clockSeconds;
// Plays a song's preview for games that use audio; nil for the rest.
@property (nonatomic, readonly) SGGameMusic *music;

// ---- hooks, overridden by each game ----
+ (SGGameKind)game;
- (NSString *)instructions;          // one line under the game's name on the start screen
- (NSInteger)rounds;                 // SGGameRounds by default
- (BOOL)lowerIsBetter;               // SGGameLowerIsBetter by default
- (NSInteger)maximumScore;           // SGGameMaximumScore by default
- (NSString *)scoreVariant;          // "points" or "moves"
- (NSString *)scoreArt;              // an SF Symbol for the score
- (BOOL)usesAudio;
- (UIView *)makeBoard;               // the game's own view, added to the stage
- (void)layoutBoard:(UIView *)board inStage:(CGRect)stage;
- (void)startPlay;                   // the first round, or the next one
- (void)stopPlay;                    // pause whatever the board is doing
- (UIView *)startAccessory;          // an extra control on the start screen (lyric music)
- (void)startChoiceChanged;          // the accessory changed
- (NSArray<SGGameStat *> *)resultStats;

// ---- the shell's own, for subclasses to drive ----
- (CGRect)stageRect;
- (void)setScore:(NSInteger)score animated:(BOOL)animated;
- (void)setRound:(NSInteger)round animated:(BOOL)animated;
- (void)startClock;
- (void)stopClock;
// The run is over: records the best and shows the result.
- (void)finish;
- (void)finishRecording:(BOOL)record;
- (void)showResult:(NSInteger)score best:(NSInteger)best newBest:(BOOL)newBest;
- (void)after:(NSTimeInterval)delay run:(void (^)(void))block;
- (UILabel *)labelWithSize:(CGFloat)size color:(UIColor *)color lines:(NSInteger)lines;
- (void)playTapped;
- (void)closeTapped;
// Adds points to the score and moves to the next round, or finishes after the last.
- (void)award:(NSInteger)points;
- (void)nextRound;

@end
