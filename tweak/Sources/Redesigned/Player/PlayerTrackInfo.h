// The track info sheet: what the song playing is made of, drawn from the player's own details.
//
//     SGRTrackMapView    the song map: its sections, its vocals, its playhead and its ends
//     SGRTrackMenuGroups the groups a track menu sorts its items into
//     SGRTrackMenuItem   one item of that menu
//     SGRTrackInfoSheet  the sheet: a hero, the readouts, the map, moods, the story, lineage, credits
//     SGRTrackInfoHold   the long press on the sheet's title
//
// Opened from the Adjust player page's "Track info" row, beside "Behind the artwork". Everything it
// shows comes from Shared/Player/SGTrackInfo, filled from the playing track's metadata; a field the
// player does not send is left out of the sheet rather than shown as zero. The map's seek block sends
// the player's own seek command, so touching the map seeks the song that is playing.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>
#import "Shared/Player/SGTrackInfo.h"

#pragma mark - the menu's groups

@interface SGRTrackMenuGroups : NSObject
@property (nonatomic, readonly) NSMutableArray *tiles;
@property (nonatomic, readonly) NSMutableArray *main;
@property (nonatomic, readonly) NSMutableArray *feedback;
@property (nonatomic, readonly) NSMutableArray *more;
@property (nonatomic, readonly) NSMutableArray *destructive;
@end

@interface SGRTrackMenuItem : NSObject
@property (nonatomic, strong) UIView *more;
@property (nonatomic, strong) UICollectionView *list;
@property (nonatomic, copy) NSString *kind;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *subtitle;
@property (nonatomic, copy) NSString *identity;
@property (nonatomic, strong) NSURL *song;
@end

#pragma mark - the song map

@interface SGRTrackMapView : UIView
@property (nonatomic, readonly) SGTrackInfo *info;
@property (nonatomic, strong) UIColor *accent;
// Seconds into the track; moves the playhead.
@property (nonatomic) double position;
// Called with a time when the map is touched, for the player's seek.
@property (nonatomic, copy) void (^seek)(double seconds);
- (instancetype)initWithInfo:(SGTrackInfo *)info accent:(UIColor *)accent;
// The index of the section at `seconds`, or NSNotFound.
- (NSUInteger)sectionAt:(double)seconds;
// The mean of `values` (one per `step` seconds from `from`) over `start`...`end`; 0 when none fall in.
- (double)averageOf:(NSArray<NSNumber *> *)values from:(double)from step:(double)step over:(double)start to:(double)end;
@end

#pragma mark - the hold

@interface SGRTrackInfoHold : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *title;
@property (nonatomic, copy) void (^onHold)(void);
- (instancetype)initWithTitle:(UIView *)title;
- (void)held:(UILongPressGestureRecognizer *)press;
@end

#pragma mark - the sheet

@interface SGRTrackInfoSheet : UIViewController
// The sheet for the playing track this URI names; an empty sheet when it is not the one playing.
- (instancetype)initWithURI:(NSString *)uri;
- (instancetype)initWithInfo:(SGTrackInfo *)info;
@end

// Builds the info from what is playing and presents the sheet over the app.
void SGRTrackInfoPresent(void);
