#import "NMSelfCheck.h"
#import "NMRuntimeIntrospection.h"
#import "NMCompatibilityMatrix.h"
#import "NMFeatureRegistry.h"
#import "NMEventStore.h"
#import "NMHostEnvironment.h"
#import <UIKit/UIKit.h>

@implementation NMSelfCheckResult
- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                            detail:(NSString *)detail
                            passed:(BOOL)passed
                          severity:(NMSelfCheckSeverity)severity
                          metadata:(NSDictionary<NSString *,id> *)metadata {
    self = [super init];
    if (!self) return nil;
    _identifier = [identifier copy] ?: @"";
    _title = [title copy] ?: @"";
    _detail = [detail copy] ?: @"";
    _passed = passed;
    _severity = severity;
    _metadata = [metadata copy] ?: @{};
    return self;
}
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"identifier": self.identifier,
        @"title": self.title,
        @"detail": self.detail,
        @"passed": @(self.passed),
        @"severity": @(self.severity),
        @"severityTitle": NMSelfCheckSeverityTitle(self.severity),
        @"metadata": self.metadata
    };
}
@end

static NMSelfCheckResult *NMCheck(NSString *identifier,
                                  NSString *title,
                                  NSString *detail,
                                  BOOL passed,
                                  NMSelfCheckSeverity severity,
                                  NSDictionary *metadata) {
    return [[NMSelfCheckResult alloc] initWithIdentifier:identifier
                                                   title:title
                                                  detail:detail
                                                  passed:passed
                                                severity:severity
                                                metadata:metadata];
}

NSArray<NMSelfCheckResult *> *NMRunSelfChecks(void) {
    NSMutableArray *results = [NSMutableArray array];

    NSString *bundle = NSBundle.mainBundle.bundleIdentifier ?: @"";
    BOOL bundleLooksLikeNetEase = [bundle.lowercaseString containsString:@"netease"] ||
                                  [bundle.lowercaseString containsString:@"music163"];
    [results addObject:NMCheck(@"host.bundle",
                               @"宿主 Bundle",
                               bundleLooksLikeNetEase ? @"网易云音乐宿主标识符合预期" : @"当前 Bundle 与预期网易云宿主不一致",
                               bundleLooksLikeNetEase,
                               NMSelfCheckSeverityFailure,
                               @{@"bundleIdentifier": bundle})];

    Class settingsController = NMRuntimeResolveFirstClass(NMRuntimeClassCandidatesForSettings());
    [results addObject:NMCheck(@"settings.controller",
                               @"设置控制器",
                               settingsController ? @"已找到当前设置宿主控制器" : @"未找到已知设置宿主控制器",
                               settingsController != Nil,
                               NMSelfCheckSeverityWarning,
                               @{@"resolvedClass": settingsController ? NSStringFromClass(settingsController) : @""})];

    Class arrowCell = NMRuntimeResolveFirstClass(NMRuntimeClassCandidatesForSettingsCell());
    [results addObject:NMCheck(@"settings.arrowCell",
                               @"原生设置 Cell",
                               arrowCell ? @"已识别 SettingArrowCell" : @"旧版 SettingArrowCell 未加载；不代表 RN 内嵌入口失败",
                               arrowCell != Nil,
                               NMSelfCheckSeverityInfo,
                               @{@"resolvedClass": arrowCell ? NSStringFromClass(arrowCell) : @""})];

    Class frameView = NMRuntimeResolveFirstClass(NMRuntimeClassCandidatesForSettingsFrame());
    [results addObject:NMCheck(@"settings.frame",
                               @"设置容器",
                               frameView ? @"已识别设置 FrameView" : @"旧版设置 FrameView 未加载；不代表 RN 内嵌入口失败",
                               frameView != Nil,
                               NMSelfCheckSeverityInfo,
                               @{@"resolvedClass": frameView ? NSStringFromClass(frameView) : @""})];

    NMCapability *launch = NMCompatibilityCapability(@"launch.skip");
    BOOL launchReady = launch.state == NMCapabilityStateVerified;
    [results addObject:NMCheck(@"launch.nativeSkip",
                               @"开屏原生跳过",
                               launchReady ? @"skipAction 能力已验证" : @"当前版本未满足已验证的开屏跳过条件",
                               launchReady,
                               NMSelfCheckSeverityWarning,
                               launch ? [launch dictionaryRepresentation] : @{})];

    BOOL featureRegistryReady = NMAllFeatures().count > 0;
    [results addObject:NMCheck(@"features.registry",
                               @"功能注册中心",
                               featureRegistryReady ? @"功能描述符已加载" : @"功能注册中心为空",
                               featureRegistryReady,
                               NMSelfCheckSeverityFailure,
                               @{@"featureCount": @(NMAllFeatures().count)})];

    NSDictionary *eventStats = NMEventStatistics();
    [results addObject:NMCheck(@"diagnostics.events",
                               @"事件存储",
                               @"进程级事件记录器可用",
                               eventStats != nil,
                               NMSelfCheckSeverityInfo,
                               eventStats ?: @{})];

    BOOL mainThread = NSThread.isMainThread;
    [results addObject:NMCheck(@"runtime.thread",
                               @"UI 线程",
                               mainThread ? @"自检运行在主线程" : @"自检当前不在主线程",
                               mainThread,
                               NMSelfCheckSeverityWarning,
                               @{@"mainThread": @(mainThread)})];

    NSString *systemVersion = UIDevice.currentDevice.systemVersion ?: @"";
    [results addObject:NMCheck(@"device.system",
                               @"系统版本",
                               systemVersion.length ? @"已读取 iOS 系统版本" : @"无法读取系统版本",
                               systemVersion.length > 0,
                               NMSelfCheckSeverityInfo,
                               @{@"systemVersion": systemVersion})];

    return results;
}

NSDictionary *NMSelfCheckSummary(NSArray<NMSelfCheckResult *> *results) {
    NSUInteger passed = 0;
    NSUInteger failed = 0;
    NSUInteger warnings = 0;
    NSUInteger informationalUnavailable = 0;
    NSUInteger failures = 0;
    NSMutableArray *items = [NSMutableArray array];
    for (NMSelfCheckResult *result in results ?: @[]) {
        if (result.passed) passed++;
        else if (result.severity == NMSelfCheckSeverityInfo) informationalUnavailable++;
        else failed++;
        if (!result.passed && result.severity == NMSelfCheckSeverityWarning) warnings++;
        if (!result.passed && result.severity == NMSelfCheckSeverityFailure) failures++;
        [items addObject:[result dictionaryRepresentation]];
    }
    return @{
        @"passed": @(passed),
        @"failed": @(failed),
        @"informationalUnavailable": @(informationalUnavailable),
        @"warnings": @(warnings),
        @"failures": @(failures),
        @"results": items
    };
}

NSString *NMSelfCheckSeverityTitle(NMSelfCheckSeverity severity) {
    switch (severity) {
        case NMSelfCheckSeverityInfo: return @"信息";
        case NMSelfCheckSeverityWarning: return @"警告";
        case NMSelfCheckSeverityFailure: return @"失败";
    }
    return @"未知";
}
