#import "NMPopupSuppression.h"
#import "../Core/NMDiagnostics.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMExperienceSurfacePolicy.h"
#import "../Core/NMExperienceSuppressionStats.h"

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
    if (!view || !view.window || !NMPreferenceBool(NMPreferencePopupSuppression, YES)) return;
    NSString *name = NSStringFromClass(view.class);
    NMExperienceSurfaceDecision *decision=NMEvaluateExperienceSurfaceClass(name);
    if (![NMSuppressedPopupClasses() containsObject:name] || !decision.suppress) return;
    view.hidden = YES;
    view.userInteractionEnabled = NO;
    NMRecordExperienceSuppression(@"popup_suppression",name);
    NMRecordExperienceSurfaceDecision(decision);
    NMDiagnosticLog(@"nuisance popup suppressed class=%@", name);
}
