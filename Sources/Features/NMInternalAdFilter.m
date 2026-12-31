#import "NMInternalAdFilter.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMExperienceSurfacePolicy.h"
#import "../Core/NMExperienceSuppressionEngine.h"
#import <objc/runtime.h>

static NSSet<NSString *> *NMInternalAdViewClasses(void) {
    static NSSet<NSString *> *classes;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        classes = [NSSet setWithArray:@[
            @"_TtC4STAd17SplashAdFrameView",
            @"_TtC4STAd17SplashAdImageView",
            @"_TtC4STAd17SplashAdVideoView",
            @"_TtC4STAd21SplashAdBrandMaskView",
            @"_TtC4STAd22SplashAdBackgroundView",
            @"_TtC4STAd22SplashAdBottomFillView",
            @"_TtC4STAd22SplashAdFakeLaunchView",
            @"_TtC4STAd19FeedRewardTitleView",
            @"_TtC4STAd21FeedRewardProcessView",
            @"_TtC4STAd22FeedRewardEntranceView",
            @"_TtC4STAd22FeedRewardFeedbackView",
            @"_TtC4STAd23FeedRewardDownSlideView",
            @"_TtC4STAd29FeedRewardLiveInteractionView",
            @"_TtC4STAd30FeedRewardVideoInteractionView",
            @"_TtC4STAd25RewardAdBannerContentView",
            @"_TtC4STAd25RewardAdPositionEntryView",
            @"_TtC4STAd24RewardAdEntryContentView",
            @"_TtC4STAd28RewardAdEntryContentBaseView",
            @"_TtC4STAd28RewardAdPopupBaseContentView",
            @"_TtC4STAd23RewardAdPopupBottomView",
            @"_TtC4STAd32RewardAdEntryTooltipsContentView",
            @"_TtC4STAd24FeedRewardProcessTipView",
            @"_TtC4STAd27FeedRewardFeedbackBlockView",
            @"_TtC4STAd31FeedRewardFeedBackContonierView",
            @"NMAdFreeListenGreetAdView",
            @"NMAdvertisementAdContentImageAndTextView",
            @"NMAdvertisementAdContentImageBgTextView",
            @"NMAdvertisementAdContentImageView",
            @"NMAdvertisementAdContentView",
            @"NMAdvertisementAdHeaderView",
            @"NMAdvertisementAdIncentiveSearchCell",
            @"NMAdvertisementAdNewStyleView",
            @"NMAdvertisementAdNormalView",
            @"NMAdvertisementAdTagView",
            @"NMAdvertisementAdWindowView",
            @"NMAdvertisementBtView",
            @"NMAdvertisementCardView",
            @"NMAdvertisementChooseView",
            @"NMAdvertisementCommentCell",
            @"NMAdvertisementCountdownView"
        ]];
    });
    return classes;
}

// Exact class names only. Unverified candidates fail closed when absent.
static NSDictionary<NSString *,NSString *> *NMAdSurfaceKeys(void) {
    static NSDictionary *map;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        map=@{
            @"NMAdvertisementGXCardView":@"NCMEnhance.AdSurface.banner",
            @"NMAdvertisementGXCardViewCell":@"NCMEnhance.AdSurface.banner",
            @"NMAdvertisementCardView":@"NCMEnhance.AdSurface.banner",
            @"NMSquareAdvertisementCell":@"NCMEnhance.AdSurface.feed",
            @"NMSearchAdvertisementCell":@"NCMEnhance.AdSurface.search",
            @"NMSearchHomeAdCollectionViewCell":@"NCMEnhance.AdSurface.search",
            @"RNSearchAdView":@"NCMEnhance.AdSurface.search",
            @"NMAdvertisementAdIncentiveSearchCell":@"NCMEnhance.AdSurface.search",
            @"NMAdvertisementCommentCell":@"NCMEnhance.AdSurface.comment",
            @"NMResourceCommentAdCell":@"NCMEnhance.AdSurface.comment",
            @"NMRCTPodcastAdView":@"NCMEnhance.AdSurface.podcast",
            @"NMRCTVoiceAdView":@"NCMEnhance.AdSurface.podcast",
            @"NMRNSongShareAdView":@"NCMEnhance.AdSurface.share",
            @"NMSongShareAdvertisementView":@"NCMEnhance.AdSurface.share",
            @"NMLGiftPanelBannerView":@"NCMEnhance.AdSurface.live",
            @"NMLGiftPanelAdvertisementView":@"NCMEnhance.AdSurface.live",
            @"NMAdIncentiveTopHintView":@"NCMEnhance.AdSurface.incentive",
            @"NMAdIncentiveBottomHintView":@"NCMEnhance.AdSurface.incentive",
            @"_TtC4STAd25RewardAdPositionEntryView":@"NCMEnhance.AdSurface.incentive",
            @"_TtC4STAd24RewardAdEntryContentView":@"NCMEnhance.AdSurface.incentive",
            @"_TtC4STAd32RewardAdEntryTooltipsContentView":@"NCMEnhance.AdSurface.incentive",
            @"NMPushGuideHintView":@"NCMEnhance.AdSurface.push_guide",
            @"PushPopGuideView":@"NCMEnhance.AdSurface.push_guide",
            @"OpenPushGuideAlert":@"NCMEnhance.AdSurface.push_guide",
            @"NMAdLaxinGuidePopupView":@"NCMEnhance.AdSurface.promotion",
            @"NMAdMiniBarGuideView":@"NCMEnhance.AdSurface.promotion",
            @"NMAppGuideView":@"NCMEnhance.AdSurface.promotion",
            @"NMBubbleGuideView":@"NCMEnhance.AdSurface.promotion",
            @"NMAppAnimatedGuideView":@"NCMEnhance.AdSurface.promotion"
        };
    });
    return map;
}
NSString *NMAdSurfacePreferenceForClass(NSString *name) {
    return name.length ? NMAdSurfaceKeys()[name] : nil;
}
static NSSet<NSString *> *NMAdSurfaceAllClasses(void) {
    static NSSet *classes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableSet *names=[NMInternalAdViewClasses() mutableCopy];
        [names addObjectsFromArray:NMAdSurfaceKeys().allKeys];
        classes=[names copy];
    });
    return classes;
}
static BOOL NMAdSurfaceShouldHide(NSString *name) {
    if ([NMInternalAdViewClasses() containsObject:name] &&
        NMPreferenceBool(NMPreferenceInternalAdFilter,NO)) return YES;
    NSString *key=NMAdSurfaceKeys()[name];
    if (!key) return NO;
    // App-owned push/marketing guides do not depend on the ad master.
    BOOL guide=[key hasSuffix:@".push_guide"] || [key hasSuffix:@".promotion"];
    return (guide || NMPreferenceBool(@"NCMEnhance.AdSurface.master",NO)) && NMPreferenceBool(key,NO);
}
static void NMAdSurfaceReconcile(UIView *view, NMSuppressionLifecyclePhase phase) {
    if (!view || !NSThread.isMainThread || !view.window) return;
    NSString *name=NSStringFromClass(view.class);
    if (![NMAdSurfaceAllClasses() containsObject:name]) return;
    NMExperienceSuppressionEngine *engine=[NMExperienceSuppressionEngine sharedEngine];
    if (!NMAdSurfaceShouldHide(name)) {
        if ([engine isSuppressedView:view]) [engine restoreViewIfSuppressed:view];
        return;
    }
    // Preserve existing engine's reversible view state and statistics.
    if ([engine isSuppressedView:view]) {
        [engine reassertKnownAdSuppressionForView:view module:@"internal_ads" allowlist:NMAdSurfaceAllClasses() phase:phase];
    } else if ([engine suppressKnownAdView:view module:@"internal_ads" allowlist:NMAdSurfaceAllClasses() phase:phase]) {
        NMDiagnosticLog(@"ad surface applied class=%@ preference=%@",name,NMAdSurfaceKeys()[name]?:@"legacy");
    }
}
void NMInternalAdFilterHandleView(UIView *view) {
    NMAdSurfaceReconcile(view,NMSuppressionLifecyclePhaseWindowAttach);
}
BOOL NMInternalAdFilterTracksView(UIView *view) {
    return view && [NMAdSurfaceAllClasses() containsObject:NSStringFromClass(view.class)];
}
void NMInternalAdFilterReassertView(UIView *view) {
    NMAdSurfaceReconcile(view,NMSuppressionLifecyclePhaseLayout);
}
