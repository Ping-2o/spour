// The games' image cache: a cover is asked for once, kept in memory, and handed back on the main
// queue. Nothing here is Spotify's: the games draw their own covers, so the load is a plain
// NSURLSession request with a small in-memory cache in front of it.
#import "Shared/Games/SGGames.h"

static NSCache<NSURL *, UIImage *> *SGImageCache(void) {
    static NSCache *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        cache = [NSCache new];
        cache.countLimit = 80;
    });
    return cache;
}

void SGGameLoadImage(NSURL *url, void (^done)(UIImage *image)) {
    if (!url) {
        if (done) done(nil);
        return;
    }
    UIImage *cached = [SGImageCache() objectForKey:url];
    if (cached) {
        if (done) done(cached);
        return;
    }
    [[NSURLSession.sharedSession dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        UIImage *image = data.length ? [UIImage imageWithData:data] : nil;
        if (image) [SGImageCache() setObject:image forKey:url];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (done) done(image);
        });
    }] resume];
}
