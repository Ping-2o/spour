// The best score of each game and the two choices a game remembers. The scores live in one
// dictionary under Chroma's key, keyed by the game's name: { game name: number }.
#import "Shared/Games/SGGames.h"
#import "Core/SGPrefs.h"

static NSString *SGBestKey(SGGameKind kind) {
    return SGGameName(kind);
}

static NSDictionary<NSString *, NSNumber *> *SGBestScores(void) {
    id scores = [NSUserDefaults.standardUserDefaults objectForKey:SGKeyGamesBest];
    return [scores isKindOfClass:NSDictionary.class] ? scores : @{};
}

NSInteger SGGameBest(SGGameKind kind) {
    NSNumber *best = SGBestScores()[SGBestKey(kind)];
    return best ? best.integerValue : NSIntegerMin;
}

BOOL SGGameRecordBest(SGGameKind kind, NSInteger score) {
    NSInteger best = SGGameBest(kind);
    BOOL beaten = best == NSIntegerMin || (SGGameLowerIsBetter(kind) ? score < best : score > best);
    if (!beaten) return NO;
    NSMutableDictionary *scores = [SGBestScores() mutableCopy];
    scores[SGBestKey(kind)] = @(score);
    [NSUserDefaults.standardUserDefaults setObject:scores forKey:SGKeyGamesBest];
    return YES;
}

NSInteger SGGamePuzzleSide(void) {
    NSInteger side = SGInt(SGKeyGamesPuzzleSize, 3);
    return side < 3 ? 3 : (side > 5 ? 5 : side);
}

void SGGameSetPuzzleSide(NSInteger side) {
    SGSetInt(SGKeyGamesPuzzleSize, side < 3 ? 3 : (side > 5 ? 5 : side));
}

BOOL SGGameLyricMusic(void) {
    return SGFlag(SGKeyGamesLyricMusic, YES);
}

void SGGameSetLyricMusic(BOOL on) {
    SGSetEnabled(SGKeyGamesLyricMusic, on);
}
