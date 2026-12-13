// Web player: one snapshot of what the page shows and one place it is kept, so the page, the
// preview and the settings card read the same thing (SGWebPlayerPreview draws it).
//
// A snapshot comes from two places: the page, while it is open, through the messages of
// WebPlayerJS.h, and Spotify's own player through SGWebPlayerWatch when the page has not said
// anything yet. The page's wins, since it is the one being watched.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

@interface SGWebPlayerSnapshot : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *artist;
@property (nonatomic, copy) NSString *line;       // the line being sung
@property (nonatomic, copy) NSString *nextLine;
@property (nonatomic, copy) NSString *mark;       // the page's own name in the mini browser
@property (nonatomic) double position;
@property (nonatomic) double duration;
@property (nonatomic) BOOL live;                 // the page is connected and playing
@property (nonatomic) BOOL controlled;           // this browser may control playback
@property (nonatomic) BOOL paused;
@property (nonatomic) BOOL upNext;
@property (nonatomic, strong) NSData *artworkData;
@property (nonatomic, copy) NSArray<NSString *> *pastLines;
@property (nonatomic, copy) NSArray<NSString *> *nextLines;
@property (nonatomic) NSInteger layout;
@property (nonatomic) NSInteger lyricsSize;

@property (nonatomic, readonly) double remaining;
- (instancetype)copy;
- (void)take:(NSDictionary *)values;   // keys of the payload in WebPlayerJS.h
- (NSDictionary *)values;
@end

// The page open now reads live; before it does, the preview follows Spotify's player.
SGWebPlayerSnapshot *SGWebPlayerState(void);
void SGWebPlayerSetState(SGWebPlayerSnapshot *snapshot);
void SGWebPlayerPostChange(void);
