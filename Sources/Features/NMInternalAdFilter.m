#import "NMInternalAdFilter.h"
#import "../Core/NMDiagnostics.h"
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
            @"_TtC4STAd30FeedRewardVideoInteractionView"
        ]];
    });
    return classes;
}

void NMInternalAdFilterHandleView(UIView *view) {
    if (!view || !view.window) return;
    NSString *name = NSStringFromClass(view.class);
    if (![NMInternalAdViewClasses() containsObject:name]) return;
    view.hidden = YES;
    view.userInteractionEnabled = NO;
    NMDiagnosticLog(@"internal ad view hidden class=%@", name);
}
