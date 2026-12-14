#import "NMPopupSuppression.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMExperienceSurfacePolicy.h"
#import "../Core/NMExperienceSuppressionStats.h"
#import "../Core/NMExperienceSuppressionEngine.h"

static NSSet<NSString *> *NMSuppressedPopupClasses(void) {
    static NSSet<NSString *> *classes;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        classes = [NSSet setWithArray:@[
            @"_TtC4STUg19AppStoreStarPopView",
            @"_TtC4STUg29AppStoreStarPopViewController",
            @"_TtC6BNUserP33_F30C367094DE0D9CC800105F7804C7AA22MeTabSidebarGuidePopup",
            @"_TtC6BNUserP33_3A46CA818BFC3B6BDB7BE58503E254BE21AvatarFrameGuidePopup",
            @"_TtC6BNUser19MilestoneMeTabPopup",
            @"_TtC6BNUser21MePurchasedGuidePopup",
            @"_TtC6BNPlay21ChatPanelV2GuidePopup",
            @"_TtC6BNPlay22KaraokeCloseGuidePopup",
            @"_TtC6BNPlay22KaraokeLyricGuidePopup",
            @"_TtC6BNPlay24CollectGuideElderlyPopup",
            @"_TtC6BNPlay24ListenTogetherGuidePopup",
            @"_TtC6BNPlay26GamePlayFeedModeGuidePopup",
            @"_TtC6BNPlay29ShareLyricLongPressGuidePopup",
            @"_TtC6BNPlay32ChatPanelV2AIProactiveGuidePopup",
            @"_TtC6BNPlay36ListeningModeWidgetInstallGuidePopup"
        ]];
    });
    return classes;
}

void NMPopupSuppressionHandleView(UIView *view) {
    if (!view || !NMPreferenceBool(NMPreferencePopupSuppression, YES)) return;
    NMExperienceSuppressionEngine *engine=[NMExperienceSuppressionEngine sharedEngine];
    BOOL wasSuppressed=[engine isSuppressedView:view];
    if ([engine suppressKnownAdView:view module:@"popup_suppression" allowlist:NMSuppressedPopupClasses() phase:NMSuppressionLifecyclePhaseWindowAttach] && !wasSuppressed) {
        NMDiagnosticLog(@"nuisance popup lifecycle suppression class=%@", NSStringFromClass(view.class));
    }
}

BOOL NMPopupSuppressionTracksView(UIView *view) {
    return view && [NMSuppressedPopupClasses() containsObject:NSStringFromClass(view.class)];
}

void NMPopupSuppressionReassertView(UIView *view) {
    NMExperienceSuppressionEngine *engine=[NMExperienceSuppressionEngine sharedEngine];
    if (!NMPreferenceBool(NMPreferencePopupSuppression, YES)) {
        if([engine isSuppressedView:view] && NMPopupSuppressionTracksView(view))[engine restoreViewIfSuppressed:view];
        return;
    }
    if(![engine isSuppressedView:view] && !NMPopupSuppressionTracksView(view))return;
    [engine reassertKnownAdSuppressionForView:view module:@"popup_suppression" allowlist:NMSuppressedPopupClasses() phase:NMSuppressionLifecyclePhaseLayout];
}
