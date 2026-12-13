// The pieces every game's board is built from, ported from Chroma: a plate (a rounded surface), a
// press (a control that dips under a finger), a cover and a glyph art view, an animated number, a
// progress line and a timer line, a row and a list of answer rows.
//
// They draw on the game pane's own backdrop rather than on Spotify's page, so they are the
// redesign's: white text over a dark wash, with the accent from SGRTokens.
#import <UIKit/UIKit.h>
#import "Shared/Games/SGGames.h"

// A press haptic, 0 light, 1 medium, 2 heavy; nothing under Reduce Motion.
void SGGameHaptic(NSInteger style);

typedef NS_ENUM(NSInteger, SGGameAnswerState) {
    SGGameAnswerStateIdle = 0,
    SGGameAnswerStateRight,
    SGGameAnswerStateWrong,
    SGGameAnswerStateDimmed,
};

@interface SGGamePlate : UIView
@property (nonatomic) CGFloat radius;
@end

@interface SGGamePress : UIControl
@property (nonatomic) CGFloat pressedScale;   // 0.96 by default
@property (nonatomic) NSInteger pressHaptic;
@property (nonatomic) BOOL silent;
@end

@interface SGGameCoverView : UIView
@property (nonatomic, strong) UIImage *image;
@property (nonatomic) CGFloat radius;
@property (nonatomic) BOOL shadowed;
@property (nonatomic, readonly) UIImageView *imageView;
- (void)setImage:(UIImage *)image animated:(BOOL)animated;
@end

// A glyph, or a word drawn as one, with a soft shadow. `name` is an SF Symbol.
@interface SGGameArtView : UIView
- (instancetype)initWithName:(NSString *)name;
@property (nonatomic, copy) NSString *name;
@property (nonatomic) BOOL tappable;
@property (nonatomic) BOOL grounded;
@property (nonatomic, copy) void (^tapped)(void);
@property (nonatomic, readonly) NSTimeInterval timeToSettle;
- (void)popInAfter:(NSTimeInterval)delay;
- (void)hideForEntrance;
@end

@interface SGGameNumber : UIView
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *color;
@property (nonatomic) NSTextAlignment alignment;
@property (nonatomic, readonly) NSString *text;
- (void)setValue:(NSInteger)value animated:(BOOL)animated;
- (void)setText:(NSString *)text animated:(BOOL)animated;
- (void)countTo:(NSInteger)value duration:(NSTimeInterval)duration done:(void (^)(void))done;
@end

@interface SGGameProgressLine : UIView
@property (nonatomic, strong) UIColor *fillColor;
@property (nonatomic, readonly) CGFloat progress;
- (void)setProgress:(CGFloat)progress animated:(BOOL)animated;
@end

@interface SGGameTimerLine : UIView
@property (nonatomic, strong) UIColor *fillColor;
@property (nonatomic, readonly) NSTimeInterval elapsed;
@property (nonatomic, readonly) NSTimeInterval remaining;
- (void)runFor:(NSTimeInterval)seconds done:(void (^)(void))done;
- (void)stop;
- (void)reset;
@end

@interface SGGameRow : UIView
+ (CGFloat)height;
- (instancetype)initWithArt:(NSString *)art;
@property (nonatomic, readonly) SGGameCoverView *cover;
@property (nonatomic, readonly) SGGameArtView *art;
@property (nonatomic, readonly) UILabel *titleLabel;
@property (nonatomic, readonly) UILabel *detailLabel;
@property (nonatomic, readonly) SGGameNumber *value;
- (void)showCover:(SGGameCoverView *)cover;
@end

@interface SGGameAnswerRow : SGGamePress
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *detail;
@property (nonatomic, readonly) SGGameAnswerState answerState;
- (void)setAnswerState:(SGGameAnswerState)state animated:(BOOL)animated;
@end

@interface SGGameAnswerList : UIView
@property (nonatomic) CGFloat rowHeight;
@property (nonatomic) CGFloat spacing;
@property (nonatomic) BOOL enabled;
@property (nonatomic, copy) void (^picked)(NSInteger index);
- (CGFloat)heightForCount:(NSInteger)count;
- (void)fillTitles:(NSArray<NSString *> *)titles details:(NSArray<NSString *> *)details animated:(BOOL)animated;
- (void)showSongs:(NSArray<SGGameSong *> *)songs animated:(BOOL)animated;
- (void)showWords:(NSArray<NSString *> *)words animated:(BOOL)animated;
- (void)setState:(SGGameAnswerState)state at:(NSInteger)index;
- (SGGameAnswerState)stateAt:(NSInteger)index;
- (void)resetStates;
- (SGGameAnswerRow *)rowAt:(NSInteger)index;
@end

// Listens to the player for the panes that use audio, and hands back what it heard.
@interface SGGameAudioWatch : NSObject
@property (nonatomic, copy) void (^changed)(SGGameMusicSnapshot *snapshot);
- (SGGameMusicSnapshot *)snapshot;
@end
