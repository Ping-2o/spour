// A song as the lyrics games hold it: the game's song, its lines, the question asked of them and the
// listen round, with the cover. The game's own classes live in Shared/Games, so they are typed id
// here rather than imported.
#import <UIKit/UIKit.h>

@interface SGLyricEntry : NSObject
@property (nonatomic, strong) id song;       // SGGameSong
@property (nonatomic, copy) NSArray *lines;
@property (nonatomic, strong) id question;   // SGLyricQuestion
@property (nonatomic, strong) id listen;     // SGLyricListenQuestion
@property (nonatomic, strong) UIImage *cover;
@end
