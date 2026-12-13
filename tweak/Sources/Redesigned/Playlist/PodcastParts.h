// The podcast area's own views and models (Podcast.h lists the files). Chroma builds these in its
// Playlist/Podcast group (01-core-dylib-members.md: SGRPodcastDateLine, Keeper, Pill, RowModel,
// RowOverlay, SettingsPreview, SortAnchor, SortAsk, SpeedWatcher, StageContent, TabWatch), beside the
// transcript line its transcript uses (SGRTranscriptLine, in the Misc group).
//
// Nothing here hooks Spotify. Chroma's binary gives member lists and no code, so each body is rebuilt
// from the class name, the members it holds and the strings around it; the comment on a method says
// what the reconstruction rests on.
//
// Threading: main thread only (UIKit and Core Animation objects, except the value objects).
#import <UIKit/UIKit.h>
#import "Shared/Player/PlayerState.h"

#pragma mark - the date line

// A one-line date or duration drawn by hand rather than by a label, so a row can put it on its own
// baseline with the rest of its text. `text`, `font` and `color` are what drawRect: draws.
@interface SGRPodcastDateLine : UIView
@property (nonatomic, copy) NSString *text;
@property (nonatomic, strong) UIFont *font;
@property (nonatomic, strong) UIColor *color;
@end

#pragma mark - the keeper

// Keeps one BOOL property of one view, read through KVO: `on` is the value of `keyPath` on `view`, and
// it is kept current while the keeper lives. A page uses it to follow a switch Spotify sets on a view
// it reuses rather than to read it once.
@interface SGRPodcastKeeper : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, copy) NSString *keyPath;
@property (nonatomic) BOOL on;
@end

#pragma mark - the pill

// The progress pill over an episode row: a capsule `track` with a `fill` for how much of the episode has
// played, a `glyph` (played, in progress, unplayed) and a `label` (the length or the date).
@interface SGRPodcastPill : UIView
@property (nonatomic, strong) UILabel *label;
@property (nonatomic, strong) UIImageView *glyph;
@property (nonatomic, strong) CALayer *track;
@property (nonatomic, strong) CALayer *fill;
@end

#pragma mark - the row

// One episode row's data, read off Spotify's cell: the date and length it shows, what kind of row it is
// (0 a plain episode, 1 the one playing, 2 a video episode) and how far it has played, 0...1.
@interface SGRPodcastRowModel : NSObject
@property (nonatomic, copy) NSString *date;
@property (nonatomic, copy) NSString *length;
@property (nonatomic) NSInteger kind;
@property (nonatomic) double progress;
@end

// The overlay a redesigned episode row draws over Spotify's own: the date line, the title, the
// description, the progress pill and a hairline under the row. It takes no touches, so the row's own
// controls keep working under it.
@interface SGRPodcastRowOverlay : UIView
@property (nonatomic, strong) SGRPodcastDateLine *date;
@property (nonatomic, strong) UILabel *title;
@property (nonatomic, strong) UILabel *desc;
@property (nonatomic, strong) SGRPodcastPill *pill;
@property (nonatomic, strong) CALayer *hairline;
@end

#pragma mark - the settings preview

// The small podcast page the settings rows draw themselves on: `art` is the show's cover square, kept
// in the field colour of whatever page is around it, and `observer` is the notification registration
// that keeps it current.
@interface SGRPodcastSettingsPreview : UIView
@property (nonatomic, strong) UIView *art;
@property (nonatomic, strong) id observer;
@end

#pragma mark - sorting

// An empty button that marks where a page's Sort control sits, so the sort ask can find it again after
// the list has reused the row it was in (Chroma's SGRPodcastSortAnchor has no methods of its own).
@interface SGRPodcastSortAnchor : UIButton
@end

// One sort request: the `button` that was tapped, the `row` it came from, the `sort` and `filter` it
// asked for, and when (`at`).
@interface SGRPodcastSortAsk : NSObject
@property (nonatomic, weak) UIView *button;
@property (nonatomic) NSUInteger row;
@property (nonatomic) NSUInteger sort;
@property (nonatomic) NSUInteger filter;
@property (nonatomic) double at;
@end

#pragma mark - speed

// Watches the player while a podcast plays, so the transcript and the chapter times follow the speed
// the episode is played at. It adopts the player's observer protocol (SGPlayerStateObserver) and keeps
// nothing: `playerStateDidChange:` re-reads the player every time.
@interface SGRPodcastSpeedWatcher : NSObject <SGPlayerStateObserver>
- (void)playerStateDidChange:(SPTPlayerState *)state;
@end

#pragma mark - the transcript

// One line of an episode's transcript: when it starts, what it says, and who says it. Chroma names it
// SGRTranscriptLine (01-core-dylib-members.md); the podcast area is the only place that uses it.
@interface SGRTranscriptLine : NSObject
@property (nonatomic) NSInteger start;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *speaker;
@end

#pragma mark - the stage content

// What the episode player's stage puts in the middle: the transcript or the chapters, as a table.
// Chroma's is an SGRPlayerStageContent (the Player's protocol) and draws on SGRStagePass/SGRStageClip;
// spour's Player has no such pass and its stage protocol lives in Redesigned/Player, which this part
// does not import. The class keeps the same calls and the same table, on a plain UIView.
@interface SGRPodcastStageContent : NSObject <UITableViewDataSource, UITableViewDelegate>
// YES for chapters, NO for the transcript.
- (instancetype)initForChapters:(BOOL)chapters;
@property (nonatomic, readonly) UIView *view;
// The lines shown: SGRTranscriptLine for the transcript, SGRChapter-like objects for chapters.
@property (nonatomic, copy) NSArray *lines;
@property (nonatomic, copy) NSArray *list;
@property (nonatomic) NSInteger current;
@property (nonatomic, copy) NSString *episode;
// Where to go when a row asks to browse to it.
@property (nonatomic, copy) void (^onBrowse)(NSInteger index);
- (void)placeTable;
- (void)layoutBand;
- (void)setBand:(UIEdgeInsets)band duration:(NSTimeInterval)duration;
- (void)realign;
- (void)setControlsAway:(BOOL)away;
- (BOOL)holdsControls;
- (BOOL)hidesWhenIdle;
- (void)opened;
- (void)stageWillClose;
- (void)reload;
- (NSInteger)indexAt:(double)time;
- (void)sync:(BOOL)animated;
- (void)follow:(NSInteger)index animated:(BOOL)animated;
@end

#pragma mark - the tab watch

// Keeps the Episodes, About and More Like This tabs of a show page: `heading` is the row they sit in and
// `labels` are the tab labels themselves. `place:` keeps them in their row while the tabs are on, and
// hides the row while they are off (SGRKeyPodcastTabs).
@interface SGRPodcastTabWatch : NSObject
@property (nonatomic, weak) UIView *heading;
@property (nonatomic, copy) NSArray<UILabel *> *labels;
- (void)place:(BOOL)animated;
@end
