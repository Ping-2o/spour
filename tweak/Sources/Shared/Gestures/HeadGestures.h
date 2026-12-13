// Head gestures (Mod Settings > Player > Gestures > Head gestures): with AirPods or Beats that have
// head tracking, a double nod likes the song and a shake of the head skips it, learned from how you
// move. The same file answers the hold on the cover's sides.
//
// Ported from Chroma (SGHeadGestureWatcher, SGSystemHapticsWatcher, SGHeadRing, SGHeadTrainSheet,
// SGHeadTrySheet, SGHeadTryLine and SGHeadGesturesPreview). Chroma reads CMHeadphoneMotionManager's
// attitude, counts nods and shakes against thresholds, and learns them in a training sheet; this is
// the same, with the classes declared in SGHeadMotion.h rather than linked against CoreMotion,
// because spour's Makefile does not link it (the classes are found by name at runtime).
//
//     SGHeadGestureWatcher   the motion, the nods and shakes, the actions and the learning
//     SGSystemHapticsWatcher playback, for the watcher's chime and its actions
//     SGHeadRing             the training ring
//     SGHeadTryLine          one line of the try sheet
//     SGHeadTrySheet         try a nod and a shake, marking each
//     SGHeadTrainSheet       teach your gestures: five nods, five shakes, then moving as usual
//     SGHeadGesturesPreview  the two heads at the top of the page, nodding and shaking
//
// Threading: main thread only (motion updates are delivered on the main queue).
#import <UIKit/UIKit.h>

#define SGKeyHeadGestures @"spotifyglass.gestures.head"
#define SGKeyHeadChime @"spotifyglass.gestures.head.chime"
#define SGKeyHeadNod @"spotifyglass.gestures.head.nod"
#define SGKeyHeadShake @"spotifyglass.gestures.head.shake"
#define SGKeyHeadSensitivity @"spotifyglass.gestures.head.sensitivity"
#define SGKeyHeadLearned @"spotifyglass.gestures.head.learned"

typedef NS_ENUM(NSInteger, SGHeadGestureKind) {
    SGHeadGestureKindNod,
    SGHeadGestureKindShake,
};

// What a gesture does, the choices the page lists.
typedef NS_ENUM(NSInteger, SGHeadAction) {
    SGHeadActionLike,
    SGHeadActionSkip,
    SGHeadActionPlayPause,
    SGHeadActionShuffle,
    SGHeadActionRepeat,
};

NSArray<NSString *> *SGHeadActionNames(void);
NSArray<NSString *> *SGHeadSensitivityNames(void);
SGHeadAction SGHeadGestureAction(SGHeadGestureKind kind);
// The stored learned profile (nil before any training), and the line the page shows about the
// state of head gestures on this iPhone.
NSDictionary *SGHeadGesturesLearned(void);
NSString *SGHeadGesturesStatus(void);
// Whether this iPhone and these headphones can read head movement now.
BOOL SGHeadGesturesAvailable(void);
BOOL SGHeadGesturesListening(void);
// The switch or one of its settings changed: starts or stops the watcher, and reads the settings.
void SGHeadGesturesSettingsChanged(void);
// While a try sheet is open: gestures are reported, but nothing is liked or skipped.
void SGHeadGesturesSetTrial(BOOL trial);
// The training sheet's side of learning; the learned profile is stored under SGKeyHeadLearned.
void SGHeadGesturesBeginLearning(void);
NSDictionary *SGHeadGesturesEndLearning(void);
void SGHeadGesturesForgetLearned(void);

// A nod or a shake was recognised. userInfo[@"kind"] is a boxed SGHeadGestureKind.
extern NSNotificationName const SGHeadGestureDidHappenNotification;
// Headphones connected or disconnected, or the availability changed.
extern NSNotificationName const SGHeadMotionDidChangeNotification;
// One gesture counted while learning. userInfo: @"kind", @"count", @"amplitude".
extern NSNotificationName const SGHeadLearningProgressNotification;

#pragma mark - the watcher

@interface SGHeadGestureWatcher : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly, getter=isListening) BOOL listening;
@property (nonatomic, readonly) BOOL headphonesConnected;
// Starts the headphone motion updates when the switch is on and they are available, stops them
// otherwise.
- (void)start;
- (void)stop;
- (void)beginLearning;
- (NSDictionary *)endLearning;
@end

// Follows the player so the watcher knows whether something is playing, and offers the activation
// chime only where the iPhone can play one.
@interface SGSystemHapticsWatcher : NSObject
+ (instancetype)shared;
@property (nonatomic, readonly, getter=isPlaying) BOOL playing;
+ (BOOL)mayChime;
@end

#pragma mark - the page's views

// The two heads at the top of the head gestures page, nodding and shaking in turn with what each one
// is set to.
@interface SGHeadGesturesPreview : UIView
- (void)refresh;
- (void)animate:(BOOL)animate;
- (void)setPinnedPaused:(BOOL)paused;
@end

// The training ring: ticks around a circle, a dot at the progress and a check when done.
@interface SGHeadRing : UIView
@property (nonatomic) CGPoint offset;
@property (nonatomic) BOOL done;
- (void)drawFill:(double)fill lit:(double)lit strength:(double)strength color:(UIColor *)color;
@end

// One nod or shake line of the try sheet: what to do, how it went, and a mark.
@interface SGHeadTryLine : UIView
- (instancetype)initWithTitle:(NSString *)title symbol:(NSString *)symbol;
- (void)counted:(NSString *)note;
- (void)missed:(NSString *)note;
@end

// Try a nod and a shake: the pad, the dot that follows the head, and a line each.
@interface SGHeadTrySheet : UIViewController
- (void)seen:(BOOL)seen hint:(NSString *)hint;
- (void)finish;
@end

// Teach your gestures: five nods, five shakes, then moving as usual, then what was learned.
@interface SGHeadTrainSheet : UIViewController
- (void)begin:(NSInteger)phase;
- (void)show;
- (void)showText;
- (void)seen:(NSString *)seen;
- (void)stepDone;
- (void)next;
- (void)redo;
- (void)learn;
- (void)learned:(NSDictionary *)learned;
- (void)act;
- (void)finish;
- (void)tick;
@end
