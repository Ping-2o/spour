// The audio ad between songs, which the two delegates in AdNetwork.x never see.
//
// A song's ad break is fetched by the player core itself, and the core does its HTTP through a
// URLSession delegate of its own, SPTCoreURLSessionDataDelegate -- not through SPTDataLoaderService
// (spclient) or HttpClientURLSession, which is where AdNetwork.x's /ads/ and /ad-logic/ blocks sit.
// So the request that gets the ad break never reaches them, and the break plays: which is the audio
// ad that comes up mid-playlist with nothing in the log to show for it.
//
// EeveeSpotifyReincarnated hooks this same delegate for this same reason (its CoreURLSessionAdsKill:
// "the /ads/ and /ad-logic/ blocks in SpotifyResponsePatcher never see the core's ad-break requests
// (ads/v3/ads, ad-logic/prefetch, ad-logic/v3/config, ...)"). It cancels at the response, which is
// the earliest point that has the URL, so the core treats the fetch as failed and skips the break
// instead of rendering it.
#import "Core/SGCore.h"
#import "AdBlock.h"

static BOOL sg_adsOn(void) {
    return SGFlag(SGKeyHideAds, YES) || SGFlag(SGKeyFakePremium, YES);
}

// The paths an ad break is fetched from, lowercased. Kept to what the ad system uses so a track
// fetch is never mistaken for one.
static BOOL adBreakURL(NSURL *url) {
    NSString *path = url.path.lowercaseString ?: @"";
    NSString *host = url.host.lowercaseString ?: @"";
    if ([path containsString:@"/ads/"]) return YES;
    if ([path containsString:@"ad-logic"]) return YES;
    if ([path containsString:@"/ad-slot"]) return YES;
    if ([path containsString:@"/ad-inventory"]) return YES;
    if ([path containsString:@"/dac/view/"]) return YES;
    if ([path containsString:@"/adbreak"]) return YES;
    if ([path containsString:@"/ad-break"]) return YES;
    if ([path containsString:@"adbreakcontext"]) return YES;
    if ([path containsString:@"/esperanto/"] && ([path containsString:@"ad"] || [path containsString:@"slot"])) return YES;
    return [host hasPrefix:@"aet."] || [host containsString:@"doubleclick"] || [host containsString:@"googlesyndication"];
}

%group CoreAds

%hook SPTCoreURLSessionDataDelegate
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))handler {
    NSURL *url = task.currentRequest.URL ?: task.originalRequest.URL;
    if (sg_adsOn() && adBreakURL(url)) {
        SGAdBlockCountOne(@"Requests");
        SGLog(@"adblock: cancelled the ad break the player core asked for (%@%@)", url.host, url.path);
        handler(NSURLSessionResponseCancel);
        return;
    }
    %orig;
}
%end

%end

void SGStartCoreAdBlock(void) {
    if (!sg_adsOn()) return;
    // Only where the core's delegate is there to hook; everything else about the ad blocking is
    // unchanged without it.
    if (!NSClassFromString(@"SPTCoreURLSessionDataDelegate")) return;
    %init(CoreAds);
    SGLog(@"adblock: the player core's own ad fetches are answered cancelled");
}
