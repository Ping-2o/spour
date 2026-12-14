// A playlist page read into the songs the games are made from. Spotify's playlist model is private
// and differs between builds, so nothing here is assumed: the page's header view model is asked for
// the fields by name, and the songs are found by walking the model's object graph (and, failing
// that, the list's cells) for the first array that reads as tracks.
#import "Shared/Games/SGGames.h"
#import "Core/SGRuntime.h"
#import <objc/runtime.h>
#import <objc/message.h>

static id SGValue(id object, NSString *name);

static UIViewController *SGViewControllerOf(id object) {
    id current = object;
    while (current && ![current isKindOfClass:UIViewController.class]) {
        current = [current isKindOfClass:UIResponder.class] ? [(UIResponder *)current nextResponder] : nil;
    }
    return current;
}

static NSInteger SGNumber(id object, NSString *name) {
    id value = SGValue(object, name);
    return [value isKindOfClass:NSNumber.class] ? [(NSNumber *)value integerValue] : 0;
}

#pragma mark - the page's model

static id SGHeaderModel(id object) {
    // PlaylistHeader.x reads the same two links: headerController, then defaultHeaderViewModel.
    id current = object;
    if ([current isKindOfClass:UIView.class]) current = [(UIView *)current nextResponder];
    while (current && ![NSStringFromClass([current class]) hasPrefix:@"SPTFreeTierPlaylistEncoreHeaderViewController"]) {
        current = [current isKindOfClass:UIResponder.class] ? [(UIResponder *)current nextResponder] : nil;
    }
    if (!current) {
        // A page handed over directly: find the header under it.
        NSMutableArray *stack = [NSMutableArray arrayWithObject:object];
        while (stack.count && !current) {
            id next = stack.lastObject;
            [stack removeLastObject];
            if ([NSStringFromClass([next class]) hasPrefix:@"SPTFreeTierPlaylistEncoreHeaderViewController"]) { current = next; break; }
            if ([next isKindOfClass:UIViewController.class]) [stack addObjectsFromArray:[(UIViewController *)next childViewControllers]];
            if ([next isKindOfClass:UIView.class]) [stack addObjectsFromArray:[(UIView *)next subviews]];
        }
    }
    SEL controllerSel = NSSelectorFromString(@"headerController");
    if (![current respondsToSelector:controllerSel]) return nil;
    id controller = ((id (*)(id, SEL))objc_msgSend)(current, controllerSel);
    SEL modelSel = NSSelectorFromString(@"defaultHeaderViewModel");
    if (![controller respondsToSelector:modelSel]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(controller, modelSel);
}

static id SGValue(id object, NSString *name) {
    if (!object) return nil;
    SEL selector = NSSelectorFromString(name);
    if (![object respondsToSelector:selector]) return nil;
    return ((id (*)(id, SEL))objc_msgSend)(object, selector);
}

static NSString *SGText(id object, NSArray<NSString *> *names) {
    for (NSString *name in names) {
        id value = SGValue(object, name);
        if ([value isKindOfClass:NSString.class] && [value length]) return value;
    }
    return nil;
}

static NSURL *SGPicture(id object) {
    for (NSString *name in @[@"coverArtURL", @"pictureURL", @"imageURL", @"artworkURL"]) {
        id value = SGValue(object, name);
        if ([value isKindOfClass:NSURL.class]) return value;
        if ([value isKindOfClass:NSString.class]) return [NSURL URLWithString:value];
    }
    return nil;
}

#pragma mark - finding the tracks

static NSArray<SGGameSong *> *SGSongsInArray(NSArray *array) {
    NSMutableArray<SGGameSong *> *songs = [NSMutableArray array];
    for (id item in array) {
        SGGameSong *song = [SGGameSong songWithModel:item];
        if (song) [songs addObject:song];
    }
    return songs.count ? songs : nil;
}

// The first array in `object`'s object graph that reads as a list of songs. Depth and count are
// capped: a playlist model holds the whole library behind it and the walk must not follow it.
static NSArray<SGGameSong *> *SGSongsIn(id object, int depth) {
    if (!object || depth < 0) return nil;
    if ([object isKindOfClass:NSArray.class]) return SGSongsInArray(object);
    if ([object isKindOfClass:NSDictionary.class]) {
        for (NSString *key in @[@"items", @"tracks", @"trackList", @"playlistItems"]) {
            NSArray *songs = SGSongsIn(((NSDictionary *)object)[key], depth - 1);
            if (songs) return songs;
        }
        return nil;
    }
    for (NSString *name in @[@"items", @"tracks", @"trackList", @"playlistItems", @"rows", @"contentList"]) {
        NSArray *songs = SGSongsIn(SGValue(object, name), depth - 1);
        if (songs) return songs;
    }
    unsigned int count = 0;
    Ivar *ivars = class_copyIvarList([object class], &count);
    NSArray *found = nil;
    for (unsigned int i = 0; i < count && !found && i < 64; i++) {
        // An empty encoding is a Swift enum/struct/scalar, not an object: never retain it.
        found = SGSongsIn(SGCheckedObjectIvar(object, ivars[i], nil), depth - 1);
    }
    free(ivars);
    return found;
}

// What the list has drawn: each cell's own model, which is a track even when the page's model keeps
// its tracks somewhere the walk above did not reach.
static NSArray<SGGameSong *> *SGSongsInViews(UIView *root) {
    NSMutableArray<SGGameSong *> *songs = [NSMutableArray array];
    NSMutableArray *stack = [NSMutableArray arrayWithObject:root];
    while (stack.count) {
        UIView *view = stack.lastObject;
        [stack removeLastObject];
        if ([view isKindOfClass:UICollectionViewCell.class] || [view isKindOfClass:UITableViewCell.class]) {
            NSArray *found = SGSongsIn(view, 2);
            if (found) [songs addObjectsFromArray:found];
        }
        [stack addObjectsFromArray:view.subviews];
    }
    // The same track is in as many cells as it was drawn in.
    NSMutableArray *unique = [NSMutableArray array];
    NSMutableSet *seen = [NSMutableSet set];
    for (SGGameSong *song in songs) {
        NSString *key = song.uri ?: song.title;
        if ([seen containsObject:key]) continue;
        [seen addObject:key];
        [unique addObject:song];
    }
    return unique.count ? unique : nil;
}

SGGameListPage *SGGameListPageFromObject(id object) {    if (!object) return nil;
    SGGameListPage *page = [SGGameListPage new];
    id model = SGHeaderModel(object);
    page.name = SGText(model, @[@"playlistName", @"name"]);
    page.picture = SGPicture(model);
    page.length = SGNumber(model, @"length");
    page.position = SGNumber(model, @"position");
    id truncated = SGValue(model, @"truncated");
    page.truncated = [truncated isKindOfClass:NSNumber.class] && [(NSNumber *)truncated boolValue];
    page.shape = SGText(model, @[@"formatListType", @"shape"]) ?: @"playlist";
    page.contextURI = SGText(model, @[@"playlistURI", @"contextURI", @"uri"]);
    NSArray<SGGameSong *> *songs = SGSongsIn(model, 3);
    if (!songs.count) {
        NSMutableArray *views = [NSMutableArray array];
        if ([object isKindOfClass:UIView.class]) [views addObject:object];
        if ([object isKindOfClass:UIViewController.class] && [(UIViewController *)object viewIfLoaded]) {
            [views addObject:[(UIViewController *)object view]];
        }
        if ([object isKindOfClass:UIResponder.class]) {
            UIViewController *owner = SGViewControllerOf(object);
            if (owner.viewIfLoaded) [views addObject:owner.view];
        }
        for (UIView *view in views) {
            songs = SGSongsInViews(view);
            if (songs.count) break;
        }
    }
    page.items = songs ?: @[];
    return page;
}

SGGameDeck *SGGameDeckFromListPage(SGGameListPage *list) {
    if (!list) return nil;
    SGGameDeck *deck = [SGGameDeck new];
    deck.contextURI = list.contextURI;
    deck.name = list.name;
    deck.pictureURL = list.picture;
    deck.songs = [list.items sortedArrayUsingComparator:^NSComparisonResult(SGGameSong *a, SGGameSong *b) {
        return [a.title localizedCaseInsensitiveCompare:b.title];
    }];
    NSMutableArray<SGGameSong *> *withCover = [NSMutableArray array];
    NSMutableArray<SGGameSong *> *withYear = [NSMutableArray array];
    for (SGGameSong *song in deck.songs) {
        if (song.coverURL) [withCover addObject:song];
        if (song.year > 1000) [withYear addObject:song];
    }
    deck.coverSongs = withCover;
    deck.yearSongs = withYear;
    return deck;
}

@implementation SGGameListPage
@end
