// See SGLockStyleRows.h.
#import "Core/SGCore.h"
#import "Shared/LockScreen/SGLockStyle.h"
#import "Shared/LockScreen/SGLSEngine.h"
#import "Shared/LockScreenArtwork/LockScreenArtwork.h"
#import "Shared/LockScreenLyrics/LockScreenLyrics.h"
#import "SGLockStyleRows.h"
#import "SGLockStyleStore.h"

@implementation SGLockLikeRow

- (instancetype)init {
    if ((self = [super init])) {
        self.title = @"Like on the lock screen";
        self.symbol = @"star";
    }
    return self;
}

- (NSString *)subtitle {
    return @"The star likes the song when tapped";
}

@end

@implementation SGLockStarFreeRow

- (instancetype)init {
    if ((self = [super init])) {
        self.title = @"Star switches artwork and lyrics";
        self.symbol = @"star.square";
    }
    return self;
}

- (NSString *)key {
    return SGKeyLockStyleModeStar;
}

- (NSString *)subtitle {
    return @"The star in the widget picks which one shows";
}

@end

static SGModRow *styleRow(void) {
    SGModRow *row = SGPageRow(@"Style", ^UIViewController *{ return [[SGLockStyleStore alloc] init]; });
    row.symbol = @"lock.rectangle.stack";
    row.value = ^NSString *{
        SGLockStyle *style = SGLockStyleCurrent();
        return style.name.length ? style.name : @"Classic";
    };
    return row;
}

static SGModRow *engineRow(void) {
    NSString *custom = [NSUserDefaults.standardUserDefaults stringForKey:SGKeyLockStyleEngine];
    if (!custom.length) return nil;
    SGModRow *row = SGActionRow(@"Engine", @"A script of your own is in use", ^{
        [NSUserDefaults.standardUserDefaults removeObjectForKey:SGKeyLockStyleEngine];
        [NSNotificationCenter.defaultCenter postNotificationName:SGLockStyleLibraryDidChange object:nil];
    });
    row.symbol = @"curlybraces";
    row.value = ^NSString *{ return @"Custom"; };
    return row;
}

NSArray<SGModRow *> *SGLockStyleRows(void) {
    NSMutableArray<SGModRow *> *rows = [NSMutableArray arrayWithObject:styleRow()];
    [rows addObjectsFromArray:SGAnimatedArtworkRows()];
    [rows addObject:SGSwitchRow(@"Always animated", @"Keep the style moving while the clock stands still", SGKeyLockStyleAlwaysAnimated)];
    [rows addObject:[[SGLockStarFreeRow alloc] init]];
    [rows addObject:SGSwitchRow(@"Star stays on its mode", @"Do not spring back after the star switches", SGKeyLockStyleModeStarUnheld)];
    [rows addObject:SGSwitchRow(@"Lyrics in the artwork", @"Draw the line into the cover itself", SGKeyLockScreenLyricsArtwork)];
    SGModRow *clip = SGSwitchRow(@"Clip the line", @"Keep it inside the artwork's shape", SGKeyLockScreenLyricsArtworkClip);
    clip.visible = ^BOOL { return SGFlag(SGKeyLockScreenLyricsArtwork, NO); };
    [rows addObject:clip];
    [rows addObject:SGSwitchRow(@"Lock screen lyrics", @"Current line in place of the artist", SGKeyLockScreenLyrics)];
    SGModRow *engine = engineRow();
    if (engine) [rows addObject:engine];
    return rows;
}
