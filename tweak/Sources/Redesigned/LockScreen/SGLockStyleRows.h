// The rows the lock screen style page is made of, and the two row kinds the style's star button
// needs: one that likes the song, one that turns the star into the mode switch for free.
#import <UIKit/UIKit.h>
#import "Settings/SGModPage.h"

@interface SGLockLikeRow : SGModRow
@end

@interface SGLockStarFreeRow : SGModRow
@end

// Every lock screen style row, in order; App/Pages.m puts them on the Lock screen page.
NSArray<SGModRow *> *SGLockStyleRows(void);
