// The services behind every ad surface and Premium prompt, each an SPTService Spotify starts by
// sending it -load. Hooked to do nothing, the surface is never built: the brand ad on Home, the card
// under the player, the sponsored playlist header, the sponsorship on the now playing bar, the
// in-stream ad, and the sheets and cards that sell Premium. The two views are a fallback for a
// header or banner already on screen before its service was silenced.
#import "Core/SGCore.h"
#import "AdBlock.h"

static void takeDown(UIView *view) {
    view.hidden = YES;
    view.userInteractionEnabled = NO;
    if (view.superview) [view removeFromSuperview];
}

%group Ads

%hook _TtC19AdsPlatform_AdsImpl14AdsServiceImpl
- (void)load { SGAdBlockCountOne(@"Ad services"); }
%end
%hook _TtC29AdsNowPlaying_InStreamAdsImpl18InStreamAdsService
- (void)load { SGAdBlockCountOne(@"Ad services"); }
%end
%hook _TtC29AdsNowPlaying_EmbeddedNPVImpl22EmbeddedNPVServiceImpl
- (void)load { SGAdBlockCountOne(@"Ad services"); }
%end
%hook _TtC36AdsStandalone_LeavebehindAdsBaseImpl25LeavebehindAdsBaseService
- (void)load { SGAdBlockCountOne(@"Ad services"); }
%end
%hook _TtC36AdsStandalone_LeavebehindAdsBaseImpl33LeavebehindAdsBaseInternalService
- (void)load { SGAdBlockCountOne(@"Ad services"); }
%end
%hook _TtC35AdsEmbedded_AdsSponsoredContextImpl30AdsSponsoredContextServiceImpl
- (void)load { SGAdBlockCountOne(@"Ad services"); }
%end
%hook _TtC48AdsEmbedded_AdsSponsoredContextNPBAttachmentImpl43AdsSponsoredContextNPBAttachmentServiceImpl
- (void)load { SGAdBlockCountOne(@"Ad services"); }
%end
%hook _TtC42AdsEmbedded_AdsSponsoredPlaylistHeaderImpl37AdsSponsoredPlaylistHeaderServiceImpl
- (void)load { SGAdBlockCountOne(@"Ad services"); }
%end
%hook _TtC20NativeAds_LoggerImpl26NativeAdsLoggerServiceImpl
- (void)load { SGAdBlockCountOne(@"Ad services"); }
%end
// The leavebehind card among the player's scroll cards. It has no -load; its card is added the way
// lyrics and credits add theirs, so it is kept off the list instead.
%hook _TtC32AdsEmbedded_EmbeddedCTACardsImpl23EmbeddedCTACardsService
- (void)registerScrollProviderIn:(id)registry { SGAdBlockCountOne(@"Ad services"); }
%end

%hook _TtC18AdsPlatform_ECMKit37AdsSponsoredPlaylistHeaderCentralView
- (void)didMoveToSuperview {
    %orig;
    takeDown((UIView *)self);
}
%end

%end

%group Upsells

%hook _TtC19Upsells_ServiceImpl18UpsellsServiceImpl
- (void)load { SGAdBlockCountOne(@"Upsell services"); }
%end
%hook _TtC31PremiumUpsell_UpsellServiceImpl17UpsellServiceImpl
- (void)load { SGAdBlockCountOne(@"Upsell services"); }
%end
%hook _TtC45ReinventFree_ContextualUpsellPremiumPromoImpl39ContextualUpsellPremiumPromoServiceImpl
- (void)load { SGAdBlockCountOne(@"Upsell services"); }
%end
%hook _TtC40Referrals_ReferralsUpsellCardElementImpl37ReferralsUpsellCardElementServiceImpl
- (void)load { SGAdBlockCountOne(@"Upsell services"); }
%end
%hook _TtC31ReinventFree_DownloadUpsellImpl21DownloadUpsellService
- (void)load { SGAdBlockCountOne(@"Upsell services"); }
%end
%hook _TtC28Jam_FreeHostedJamsUpsellImpl31FreeHostedJamsUpsellServiceImpl
- (void)load { SGAdBlockCountOne(@"Upsell services"); }
%end
%hook _TtC30Jam_FreeUserSkipUpsellPageImpl29FreeUserSkipUpsellPageService
- (void)load { SGAdBlockCountOne(@"Upsell services"); }
%end
%hook _TtC38Jam_FreeUserShuffleUpsellSheetPageImpl37FreeUserShuffleUpsellSheetPageService
- (void)load { SGAdBlockCountOne(@"Upsell services"); }
%end

%hook _TtC13Upsells_UIKit29SelfLoadingUpsellBannerUIView
- (void)didMoveToSuperview {
    %orig;
    takeDown((UIView *)self);
}
%end

%end

// The ad services are Swift classes, and Swift registers its classes in the Objective-C runtime
// lazily -- not at dylib load, which is when this runs. Hooking one that is not there yet is a
// silent no-op, so the service is left running and its ad renders, with nothing in the log to say
// why. EeveeSpotifyReincarnated hit the same wall ("build-3 tester log: every scroll-feed service
// kill skipped as unavailable while the ad rendered"). So the group is taken now if the classes are
// up, and otherwise once they appear: every attempt is guarded so the group is never taken twice,
// which would double-hook and call the replacement from itself.
static BOOL sg_adsTaken, sg_upsellsTaken;

static BOOL classesThere(NSArray<NSString *> *names) {
    for (NSString *name in names) {
        if (!NSClassFromString(name)) return NO;
    }
    return YES;
}

static NSArray<NSString *> *adServiceClasses(void) {
    return @[
        @"_TtC19AdsPlatform_AdsImpl14AdsServiceImpl",
        @"_TtC29AdsNowPlaying_InStreamAdsImpl18InStreamAdsService",
        @"_TtC29AdsNowPlaying_EmbeddedNPVImpl22EmbeddedNPVServiceImpl",
        @"_TtC36AdsStandalone_LeavebehindAdsBaseImpl25LeavebehindAdsBaseService",
        @"_TtC36AdsStandalone_LeavebehindAdsBaseImpl33LeavebehindAdsBaseInternalService",
        @"_TtC35AdsEmbedded_AdsSponsoredContextImpl30AdsSponsoredContextServiceImpl",
        @"_TtC48AdsEmbedded_AdsSponsoredContextNPBAttachmentImpl43AdsSponsoredContextNPBAttachmentServiceImpl",
        @"_TtC42AdsEmbedded_AdsSponsoredPlaylistHeaderImpl37AdsSponsoredPlaylistHeaderServiceImpl",
        @"_TtC20NativeAds_LoggerImpl26NativeAdsLoggerServiceImpl",
        @"_TtC32AdsEmbedded_EmbeddedCTACardsImpl23EmbeddedCTACardsService",
        @"_TtC18AdsPlatform_ECMKit37AdsSponsoredPlaylistHeaderCentralView",
    ];
}

static NSArray<NSString *> *upsellServiceClasses(void) {
    return @[
        @"_TtC19Upsells_ServiceImpl18UpsellsServiceImpl",
        @"_TtC31PremiumUpsell_UpsellServiceImpl17UpsellServiceImpl",
        @"_TtC45ReinventFree_ContextualUpsellPremiumPromoImpl39ContextualUpsellPremiumPromoServiceImpl",
        @"_TtC40Referrals_ReferralsUpsellCardElementImpl37ReferralsUpsellCardElementServiceImpl",
        @"_TtC31ReinventFree_DownloadUpsellImpl21DownloadUpsellService",
        @"_TtC28Jam_FreeHostedJamsUpsellImpl31FreeHostedJamsUpsellServiceImpl",
        @"_TtC30Jam_FreeUserSkipUpsellPageImpl29FreeUserSkipUpsellPageService",
        @"_TtC38Jam_FreeUserShuffleUpsellSheetPageImpl37FreeUserShuffleUpsellSheetPageService",
        @"_TtC13Upsells_UIKit29SelfLoadingUpsellBannerUIView",
    ];
}

// Taken once each, when their classes are up. Returns how many of the two are still waiting.
static NSUInteger takeWhatIsUp(void) {
    NSUInteger waiting = 0;
    if (SGFlag(SGKeyHideAds, YES) && !sg_adsTaken) {
        if (classesThere(adServiceClasses())) {
            sg_adsTaken = YES;
            %init(Ads);
            SGLog(@"adblock: ad services silenced (classes were up)");
        } else {
            waiting++;
        }
    }
    if (SGFlag(SGKeyHideUpsells, YES) && !sg_upsellsTaken) {
        if (classesThere(upsellServiceClasses())) {
            sg_upsellsTaken = YES;
            %init(Upsells);
        } else {
            waiting++;
        }
    }
    return waiting;
}

static void retryLater(int tries) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (!takeWhatIsUp()) return;
        if (tries < 11) retryLater(tries + 1);
    });
}

%ctor {
    // The core's own ad fetches first: they are the audio ad between songs, and they never pass
    // through the two delegates AdNetwork.x hooks (CoreAdBlock.x says why).
    SGStartCoreAdBlock();
    NSUInteger waiting = takeWhatIsUp();
    if (waiting) {
        // The classes were not registered yet. Retried a few times over the first seconds and once
        // more at the first foreground, which is after the runtime is warm; a build where one is
        // genuinely gone keeps waiting, and said so above.
        SGLog(@"adblock: %lu ad/upsell service classes were not up yet; taking them when they are", (unsigned long)waiting);
        retryLater(0);
        [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            takeWhatIsUp();
        }];
    }
}
