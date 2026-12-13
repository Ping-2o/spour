// What an import found: how many entries it read and added, and why the rest stayed out (too
// short, already there, no name, unreadable), with the first and last play it added.
#import <Foundation/Foundation.h>

@class SGStatsPlay;

@interface SGStatsTally : NSObject

@property (nonatomic) int64_t read;
@property (nonatomic) int64_t imported;
@property (nonatomic) int64_t shorter;
@property (nonatomic) int64_t already;
@property (nonatomic) int64_t unnamed;
@property (nonatomic) int64_t unreadable;
@property (nonatomic) int64_t failed;
@property (nonatomic) int64_t first;
@property (nonatomic) int64_t last;

// Folds one played entry in: a nil or discarded play counts as unreadable.
- (void)add:(SGStatsPlay *)play;

@end
