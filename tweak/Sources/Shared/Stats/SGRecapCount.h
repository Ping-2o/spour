// A running count of one track, artist or album inside a recap: its time, its plays, the name it
// shows and the track it draws its cover from.
#import <Foundation/Foundation.h>

@interface SGRecapCount : NSObject

@property (nonatomic) int64_t ms;
@property (nonatomic) int64_t plays;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSString *trackKey;
@property (nonatomic, copy) NSArray<NSString *> *tracks;

@end
