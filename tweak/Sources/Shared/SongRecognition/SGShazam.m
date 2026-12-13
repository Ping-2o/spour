#import "Core/SGCore.h"
#import "SGShazam.h"
#import "SGSongCandidate.h"
#import "SGSongMatch.h"

// Both URLs are the dylib's own strings, with %@ for the locale and the signature:
//   https://amp.shazam.com/discovery/v5/%@/%@/iphone/-/tag/%@/%@?sync=true&webv3=true&sampling=true
//     &connected=&shazamapiversion=v3&sharehub=true&hubv5minorversion=v5.1&hidelb=true&video=v3
//   https://amp.shazam.com/discovery/v5/%@/%@/iphone/-/track/%@?shazamapiversion=v3&video=v3
// The user agent is Chroma's too. Which JSON fields the service answers with is not in the binary,
// so the parser reads the fields Shazam's public discovery answers are known to carry and leaves
// everything else nil rather than guessing.
static NSString *const kTagURL = @"https://amp.shazam.com/discovery/v5/%@/%@/iphone/-/tag/%@/%@?sync=true&webv3=true&sampling=true&connected=&shazamapiversion=v3&sharehub=true&hubv5minorversion=v5.1&hidelb=true&video=v3";
static NSString *const kTrackURL = @"https://amp.shazam.com/discovery/v5/%@/%@/iphone/-/track/%@?shazamapiversion=v3&video=v3";
static NSString *const kUserAgent = @"Shazam/3685 CFNetwork/1485 Darwin/23.1.0";

@implementation SGShazam {
    NSURLSessionTask *_task;
}

+ (instancetype)shared {
    static SGShazam *shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = [SGShazam new]; });
    return shared;
}

- (NSString *)language {
    NSString *code = NSLocale.currentLocale.languageCode;
    return code.length ? code : @"en";
}

- (NSString *)country {
    NSString *code = NSLocale.currentLocale.countryCode;
    return code.length ? code : @"US";
}

- (NSMutableURLRequest *)requestFor:(NSString *)url {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]];
    request.timeoutInterval = 20;
    [request setValue:kUserAgent forHTTPHeaderField:@"User-Agent"];
    [request setValue:kUserAgent forHTTPHeaderField:@"X-User-Agent"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    return request;
}

- (void)cancel {
    [_task cancel];
    _task = nil;
}

- (void)tagSignature:(NSData *)signature seconds:(double)seconds at:(double)at done:(SGShazamAnswer)done {
    if (!signature.length || seconds <= 0) {
        if (done) done(nil, @"signature too short");
        return;
    }
    [self cancel];
    NSString *base64 = [signature base64EncodedStringWithOptions:0];
    NSString *url = [NSString stringWithFormat:kTagURL, [self language], [self country],
                     NSUUID.UUID.UUIDString, base64];
    NSMutableURLRequest *request = [self requestFor:url];
    request.HTTPMethod = @"POST";
    // The body Shazam's clients send: the sample and the signature (as the data: URI the dylib names)
    // with its length, the timestamp and the timezone. Only the signature is known here; the sample
    // field repeats it, which is what a client with one signature buffer can prove.
    NSDictionary *body = @{
        @"sample": base64,
        @"signature": @{
            @"samplems": @(llround(seconds * 1000)),
            @"uri": [@"data:audio/vnd.shazam.sig;base64," stringByAppendingString:base64],
        },
        @"timestamp": @(llround(NSDate.date.timeIntervalSince1970 * 1000)),
        @"timezone": NSTimeZone.localTimeZone.name ?: @"UTC",
    };
    NSData *data = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    request.HTTPBody = data;
    __weak typeof(self) weakSelf = self;
    _task = [NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *answer, NSURLResponse *response, NSError *error) {
        typeof(self) self = weakSelf;
        self->_task = nil;
        if (error) {
            dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(nil, error.localizedDescription); });
            return;
        }
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        if (status && (status < 200 || status >= 300)) {
            dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(nil, [NSString stringWithFormat:@"HTTP %ld", (long)status]); });
            return;
        }
        NSDictionary *json = answer.length ? [NSJSONSerialization JSONObjectWithData:answer options:0 error:nil] : nil;
        SGSongMatch *match = [self matchFromJSON:json at:at];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (done) done(match, match ? nil : @"No match");
        });
    }];
    [_task resume];
}

- (void)trackForKey:(NSString *)key done:(SGShazamAnswer)done {
    if (!key.length) {
        if (done) done(nil, @"No match");
        return;
    }
    [self cancel];
    NSString *url = [NSString stringWithFormat:kTrackURL, [self language], [self country], key];
    __weak typeof(self) weakSelf = self;
    _task = [NSURLSession.sharedSession dataTaskWithRequest:[self requestFor:url] completionHandler:^(NSData *answer, NSURLResponse *response, NSError *error) {
        typeof(self) self = weakSelf;
        self->_task = nil;
        NSDictionary *json = answer.length ? [NSJSONSerialization JSONObjectWithData:answer options:0 error:nil] : nil;
        SGSongMatch *match = json ? [self matchFromJSON:json at:0] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ if (done) done(match, match ? nil : @"No match"); });
    }];
    [_task resume];
}

// The answer's shape, read defensively: track.title, track.subtitle, track.images.coverart,
// track.isrc, track.applemusicid, track.key, track.sections, and matches[].offset/timeskew/
// frequencyskew/id. Everything is optional.
- (SGSongMatch *)matchFromJSON:(NSDictionary *)json at:(double)at {
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *track = json[@"track"];
    if (![track isKindOfClass:NSDictionary.class]) return nil;
    NSString *title = track[@"title"];
    if (!title.length) return nil;
    SGSongMatch *match = [SGSongMatch new];
    match.title = title;
    match.artist = track[@"subtitle"];
    match.songKey = track[@"key"];
    match.isrc = track[@"isrc"];
    match.appleMusicID = track[@"applemusicid"] ?: track[@"apple_music_id"];
    NSString *cover = [track[@"images"] isKindOfClass:NSDictionary.class] ? track[@"images"][@"coverart"] : nil;
    if ([cover isKindOfClass:NSString.class] && cover.length) match.cover = [NSURL URLWithString:cover];
    match.sampleStart = CACurrentMediaTime();
    NSArray *matches = json[@"matches"];
    if (![matches isKindOfClass:NSArray.class]) matches = track[@"matches"];
    NSMutableArray<SGSongCandidate *> *candidates = [NSMutableArray array];
    double best = -1;
    if ([matches isKindOfClass:NSArray.class]) {
        for (NSDictionary *entry in matches) {
            if (![entry isKindOfClass:NSDictionary.class]) continue;
            SGSongCandidate *candidate = [SGSongCandidate new];
            candidate.recording = [entry[@"id"] description];
            candidate.offset = [entry[@"offset"] doubleValue];
            candidate.timeskew = [entry[@"timeskew"] doubleValue];
            candidate.frequencyskew = [entry[@"frequencyskew"] doubleValue];
            if (candidate.offset > best) best = candidate.offset;
            [candidates addObject:candidate];
        }
    }
    match.candidates = candidates;
    match.offset = best >= 0 ? best : at;
    return match;
}

@end
