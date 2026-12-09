#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <substrate.h>

// ============ 开关（改这里重新编译） ============
static BOOL const kNoAdsEnabled = YES;   // 总开关
static BOOL const kLogEnabled = NO;      // 观察日志：真机排查时改 YES

#define AMLog(fmt, ...) do { if (kLogEnabled) NSLog(@"[AMapNoAds] " fmt, ##__VA_ARGS__); } while (0)

// ============ 拦截实现 ============
// 变参声明可安全接收任意参数个数的调用（arm64 ABI 下参数走寄存器）
static void AMBlockVoid(id self, SEL _cmd, ...) {
    AMLog(@"blocked(void) %@ %@", [self class], NSStringFromSelector(_cmd));
}

static long AMBlockZero(id self, SEL _cmd, ...) {
    AMLog(@"blocked(zero) %@ %@", [self class], NSStringFromSelector(_cmd));
    return 0;
}

// ============ 已处理类去重 ============
static NSMutableSet *AMHookedSet(void) {
    static NSMutableSet *set = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = [NSMutableSet set];
    });
    return set;
}

// ============ 枚举并拦截某类的展示方法 ============
// 只拦截 void / 整数 / 布尔返回的 show/display/present 方法，
// 对象或结构体返回值的方法保守跳过，避免破坏调用契约。
static void AMHookShowMethods(NSString *className) {
    NSMutableSet *done = AMHookedSet();
    if ([done containsObject:className]) return;

    Class cls = NSClassFromString(className);
    if (!cls) {
        AMLog(@"skip(no class) %@", className);
        return;
    }
    [done addObject:className];

    unsigned int count = 0;
    Method *methods = class_copyMethodList(cls, &count);
    for (unsigned int i = 0; i < count; i++) {
        SEL sel = method_getName(methods[i]);
        const char *raw = sel_getName(sel);
        NSString *name = [NSString stringWithUTF8String:raw];
        NSString *lower = [name lowercaseString];

        if (![lower containsString:@"show"] &&
            ![lower containsString:@"display"] &&
            ![lower containsString:@"present"]) {
            continue;
        }

        const char *types = method_getTypeEncoding(methods[i]);
        if (!types) continue;

        IMP imp = NULL;
        switch (types[0]) {
            case 'v':                                      // void
                imp = (IMP)AMBlockVoid;
                break;
            case 'B': case 'c': case 'i': case 's':        // bool / char / int / short
            case 'l': case 'q': case 'I': case 'S':        // long / long long / uint / ushort
            case 'L': case 'Q':                            // ulong / ulong long
                imp = (IMP)AMBlockZero;
                break;
            default:
                continue; // 对象/结构体返回，跳过
        }

        MSHookMessageEx(cls, sel, imp, NULL);
        AMLog(@"hooked %@ %@ (%s)", className, name, types);
    }
    free(methods);
}

static void AMHookAllAds(void) {
    // ---- 穿山甲 Pangle 新版（CSJ）----
    AMHookShowMethods(@"CSJSplashAd");
    AMHookShowMethods(@"CSJSplashAdView");
    AMHookShowMethods(@"CSJAdSplashView");
    AMHookShowMethods(@"CSJSplashZoomOutView");
    AMHookShowMethods(@"CSJNativeExpressAdView");
    AMHookShowMethods(@"CSJFullScreenVideoAd");
    AMHookShowMethods(@"CSJRewardedVideoAd");
    AMHookShowMethods(@"CSJInterstitialAd");

    // ---- 穿山甲 Pangle 旧版（BU）----
    AMHookShowMethods(@"BUSplashAd");
    AMHookShowMethods(@"BUSplashAdView");
    AMHookShowMethods(@"BUSplashZoomOutView");
    AMHookShowMethods(@"BUNativeExpressAdView");
    AMHookShowMethods(@"BUNativeExpressSplashView");
    AMHookShowMethods(@"BUNativeExpressRewardedVideoAd");
    AMHookShowMethods(@"BURewardedVideoAd");
    AMHookShowMethods(@"BUFullscreenVideoAd");
    AMHookShowMethods(@"BUInterstitialAd");

    // ---- 腾讯广点通 GDT ----
    AMHookShowMethods(@"GDTSplashAd");
    AMHookShowMethods(@"GDTSplashView");
    AMHookShowMethods(@"GDTSplashZoomOutView");
    AMHookShowMethods(@"GDTNativeExpressAdView");
    AMHookShowMethods(@"GDTUnifiedNativeAdView");
    AMHookShowMethods(@"GDTRewardVideoAd");
    AMHookShowMethods(@"GDTInterstitialAd");
}

%ctor {
    if (!kNoAdsEnabled) return;

    AMHookAllAds();

    // 兜底：广告 SDK 若懒加载，3 秒后重试一次
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        AMHookAllAds();
    });

    AMLog(@"initialized");
}
