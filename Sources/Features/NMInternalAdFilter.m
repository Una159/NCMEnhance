#import "NMInternalAdFilter.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMExperienceSurfacePolicy.h"
#import "../Core/NMExperienceSuppressionStats.h"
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

void NMInternalAdFilterHandleView(UIView *view) {
    if (!view || !NMPreferenceBool(NMPreferenceInternalAdFilter, YES)) return;
    NMExperienceSuppressionEngine *engine=[NMExperienceSuppressionEngine sharedEngine];
    BOOL wasSuppressed=[engine isSuppressedView:view];
    if ([engine suppressKnownAdView:view module:@"internal_ads" allowlist:NMInternalAdViewClasses() phase:NMSuppressionLifecyclePhaseWindowAttach] && !wasSuppressed) {
        NMDiagnosticLog(@"internal ad lifecycle suppression class=%@", NSStringFromClass(view.class));
    }
}

BOOL NMInternalAdFilterTracksView(UIView *view) {
    return view && [NMInternalAdViewClasses() containsObject:NSStringFromClass(view.class)];
}

void NMInternalAdFilterReassertView(UIView *view) {
    NMExperienceSuppressionEngine *engine=[NMExperienceSuppressionEngine sharedEngine];
    if (!NMPreferenceBool(NMPreferenceInternalAdFilter, YES)) {
        if([engine isSuppressedView:view] && NMInternalAdFilterTracksView(view))[engine restoreViewIfSuppressed:view];
        return;
    }
    if(![engine isSuppressedView:view] && !NMInternalAdFilterTracksView(view))return;
    [engine reassertKnownAdSuppressionForView:view module:@"internal_ads" allowlist:NMInternalAdViewClasses() phase:NMSuppressionLifecyclePhaseLayout];
}
