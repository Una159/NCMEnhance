#import "NMDiagnosticSnapshot.h"
#import "NMBuildIdentity.h"
#import "NMDiagnostics.h"
#import "NMCompatibility.h"
#import "NMCompatibilityMatrix.h"
#import "NMFeatureRegistry.h"
#import "NMFeatureStatus.h"
#import "NMRuntimeIntrospection.h"
#import "NMEventStore.h"
#import "NMExperienceSurfacePolicy.h"
#import "NMExperienceSuppressionStats.h"
#import "NMExperienceSuppressionEngine.h"
#import "NMExperienceClassCatalog.h"
#import "NMInterfaceComponentContract.h"
#import "NMInterfaceVerificationStore.h"
#import "NMSelfCheck.h"
#import "NMHostLifecycleMonitor.h"
#import "NMCompatibilityReport.h"
#import "NMSettingsContractAnalyzer.h"
#import "NMSettingsContractValidator.h"
#import "NMSettingsRuntimeInventory.h"
#import "NMSettingsRuntimeDrift.h"
#import "NMRuntimeFingerprint.h"
#import "NMSettingsContractRegistry.h"
#import "NMRuntimeCompatibilityBaseline.h"
#import "NMNativeSettingsTransaction.h"
#import "NMNativeMutationPlan.h"
#import "NMNativeInvocationAdapter.h"
#import "NMSettingsModelConstructionContract.h"
#import "NMSettingsSectionObjectShape.h"
#import "NMSettingsSectionContract.h"
#import "NMSettingsActionContract.h"
#import "NMSettingsContractCandidate.h"
#import "NMDeviceContractVerification.h"
#import "../Features/NMNativeSettingsEvidenceCollector.h"
#import "NMSettingsContractRegistry.h"
#import "../Features/NMNativeSettingsMutationExecutor.h"
#import "../Features/NMNativeSettingsBridge.h"
#import "../Features/NMNativeSettingsBridgeEvidence.h"
#import "../Features/NMNativeSettingsProbe.h"
#import "../Features/NMInterfaceVisualAdapter.h"
#import "../Features/NMExperienceFastPath.h"
#import "../Features/NMHostSurfaceDiagnostics.h"
#import "../Features/NMSettingsHostAdapter.h"
#import "../Features/NMUniversalSettingsGesture.h"
#import "NMSettingsModelResolver.h"
#import "NMSettingsSectionContract.h"
#import <UIKit/UIKit.h>
#import <sys/utsname.h>

static NSString *NMDeviceMachine(void) {
    struct utsname systemInfo;
    if (uname(&systemInfo) != 0) return @"unknown";
    return [NSString stringWithUTF8String:systemInfo.machine] ?: @"unknown";
}

static NSArray<NSString *> *NMObservedClassNames(void) {
    NSMutableOrderedSet *names = [NSMutableOrderedSet orderedSetWithArray:@[
        @"NMLaunchAdSubBaseView", @"SettingArrowCellModel", @"SettingSwitchCellModel",
        @"SettingCellModel", @"NMTabBarController", @"NMMainViewController", @"NMAppDelegate"
    ]];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettings()];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettingsCell()];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettingsFrame()];
    return names.array;
}

static NSString *NMClassStateLabel(NSString *name) {
    if (!NSClassFromString(name)) return @"unavailable";
    return NMCompatibilityStateForClass(name) == NMCompatibilityStateVerified ? @"verified" : @"observed";
}

@interface NMDiagnosticSnapshot ()
@property(nonatomic,copy,readwrite) NSString *bundleIdentifier;
@property(nonatomic,copy,readwrite) NSString *appVersion;
@property(nonatomic,copy,readwrite) NSString *buildVersion;
@property(nonatomic,copy,readwrite) NSString *systemVersion;
@property(nonatomic,copy,readwrite) NSString *deviceModel;
@property(nonatomic,copy,readwrite) NSDate *capturedAt;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSString *> *classStates;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSNumber *> *featureStates;
@end

static NSArray<NSDictionary *> *NMBridgeEvidenceSnapshot(NSUInteger limit) {
    NSMutableArray<NSDictionary *> *items = [NSMutableArray array];
    for (NMNativeSettingsBridgeEvidence *evidence in NMSettingsBridgeEvidenceRecent(limit)) {
        NSDictionary *dictionary = [evidence dictionaryRepresentation];
        if (dictionary) [items addObject:dictionary];
    }
    return [items copy];
}

static NSDictionary *NMFeatureTestScope(NSDictionary<NSString *,NSNumber *> *states) {
    NSMutableArray<NSString *> *active=[NSMutableArray array];
    for (NSString *key in states) {
        if (states[key].boolValue) [active addObject:key];
    }
    [active sortUsingSelector:@selector(compare:)];
    NSString *mode=active.count==0 ? @"全关基线" : (active.count==1 ? @"单项开启" : @"多项开启，不能单独归因");
    return @{@"mode":mode, @"enabled":[active copy], @"total":@(states.count)};
}

@implementation NMDiagnosticSnapshot
+ (instancetype)capture {
    NMDiagnosticSnapshot *snapshot = [NMDiagnosticSnapshot new];
    NSBundle *bundle = NSBundle.mainBundle;
    NSDictionary *info = bundle.infoDictionary ?: @{};
    snapshot.bundleIdentifier = bundle.bundleIdentifier ?: @"unknown";
    snapshot.appVersion = [info[@"CFBundleShortVersionString"] description] ?: @"unknown";
    snapshot.buildVersion = [info[@"CFBundleVersion"] description] ?: @"unknown";
    snapshot.systemVersion = UIDevice.currentDevice.systemVersion ?: @"unknown";
    snapshot.deviceModel = NMDeviceMachine();
    snapshot.capturedAt = [NSDate date];

    NSMutableDictionary *classes = [NSMutableDictionary dictionary];
    for (NSString *name in NMObservedClassNames()) classes[name] = NMClassStateLabel(name);
    snapshot.classStates = classes;

    NSMutableDictionary *features = [NSMutableDictionary dictionary];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        features[feature.identifier] = @(NMFeatureIsEnabled(feature));
    }
    snapshot.featureStates = features;
    return snapshot;
}

- (NSDictionary *)dictionaryRepresentation {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyy-MM-dd'T'HH:mm:ssZZZZZ";

    NSMutableArray *events = [NSMutableArray array];
    for (NMEvent *event in NMEventRecent(100)) [events addObject:[event dictionaryRepresentation]];

    NSMutableArray *lifecycle = [NSMutableArray array];
    for (NMHostLifecycleSnapshot *snapshot in NMHostLifecycleRecent(60)) {
        [lifecycle addObject:[snapshot dictionaryRepresentation]];
    }

    NSArray *checks = NMRunSelfChecks();
    NSMutableDictionary *featureStatus=[NSMutableDictionary dictionary];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        BOOL enabled=[self.featureStates[feature.identifier] boolValue];
        featureStatus[feature.identifier]=NMFeatureStatusText(feature.identifier,enabled,feature.availability);
    }
    NMNativeMutationPlan *mutationPlan=NMBuildNativeMutationPlan(NMSettingsContractProfileForCurrentRuntime());
    return @{
        @"schema": @21,
        @"plugin": @{@"commit": NM_BUILD_COMMIT, @"build": NM_BUILD_NUMBER},
        @"capturedAt": [formatter stringFromDate:self.capturedAt ?: [NSDate date]],
        @"host": @{
            @"bundleIdentifier": self.bundleIdentifier ?: @"unknown",
            @"version": self.appVersion ?: @"unknown",
            @"build": self.buildVersion ?: @"unknown"
        },
        @"device": @{
            @"systemVersion": self.systemVersion ?: @"unknown",
            @"machine": self.deviceModel ?: @"unknown"
        },
        @"classes": self.classStates ?: @{},
        @"features": self.featureStates ?: @{},
        @"featureTestScope": NMFeatureTestScope(self.featureStates),
        @"featureStatus": featureStatus,
        @"experiencePolicy": NMExperienceSurfacePolicySnapshot() ?: @{},
        @"experienceSuppression": NMExperienceSuppressionStatistics() ?: @{},
        @"experienceSuppressionEngine": [[NMExperienceSuppressionEngine sharedEngine] snapshot] ?: @{},
        @"experienceClassCoverage": NMExperienceClassCoverageSnapshot() ?: @{},
        @"experienceFastPath": NMExperienceFastPathSnapshot() ?: @{},
        @"interfaceComponentContract": NMInterfaceComponentContractSnapshot() ?: @{},
        @"interfaceVerification": NMInterfaceVerificationSnapshot() ?: @{},
        @"interfaceVisualAdapter": NMInterfaceVisualAdapterSnapshot() ?: @{},
        @"hostSurfaceDiagnostics": NMHostSurfaceDiagnosticsSnapshot() ?: @{},
        @"compatibility": NMCompatibilityMatrixSnapshot(),
        @"compatibilityReport": [[NMCompatibilityReport capture] dictionaryRepresentation] ?: @{},
        @"settingsContracts": NMSettingsContractSnapshot() ?: @{},
        @"settingsContractValidation": NMSettingsContractValidationSnapshot() ?: @{},
        @"settingsRuntimeInventory": NMSettingsRuntimeInventorySummary() ?: @{},
        @"settingsHostDiscovery": NMSettingsHostDiscoverySnapshot() ?: @{},
        @"settingsRuntimeDrift": NMSettingsRuntimeDriftSummary() ?: @{},
        @"runtimeFingerprint": [[NMCaptureRuntimeFingerprint() dictionaryRepresentation] copy] ?: @{},
        @"settingsContractRegistry": NMSettingsContractRegistrySnapshot() ?: @{},
        @"runtimeCompatibilityBaseline": NMRuntimeCompatibilityBaselineSnapshot() ?: @{},
        @"nativeSettingsTransactions": NMNativeSettingsTransactionSummary() ?: @{},
        @"nativeSettingsMutationExecutor": [[NMNativeSettingsMutationExecutor sharedExecutor] diagnosticSnapshot] ?: @{},
        @"nativeMutationPlan": [mutationPlan dictionaryRepresentation] ?: @{},
        @"nativeInvocationAdapter": [NMNativeInvocationAdapter prepareInvocationForPlan:mutationPlan host:nil] ?: @{},
        @"arrowModelConstruction": NMSettingsArrowModelConstructionSnapshot() ?: @{},
        @"arrowActionContract": [NMResolveSettingsActionContract(@"SettingArrowCellModel") dictionaryRepresentation] ?: @{},
        @"deviceSettingsEvidence": [[NMNativeSettingsEvidenceCollector sharedCollector] snapshot] ?: @{},
        @"settingsContractCandidate": [NMBuildSettingsContractCandidate() dictionaryRepresentation] ?: @{},
        @"deviceContractVerification": NMDeviceContractVerificationSnapshot() ?: @{},
        @"sectionObjectShapes": NMSettingsSectionContractSnapshot() ?: @{},
        @"settingsProbe": NMNativeSettingsProbeSummary() ?: @{},
        @"settingsModels": NMSettingsModelResolutionSnapshot() ?: @{},
        @"settingsSections": NMSettingsSectionContractSnapshot() ?: @{},
        @"nativeSettingsBridge": [[NMNativeSettingsBridge sharedBridge] diagnosticSnapshot] ?: @{},
        @"bridgeEvidence": @{
            @"summary": NMSettingsBridgeEvidenceSummary() ?: @{},
            @"recent": NMBridgeEvidenceSnapshot(100)
        },
        @"settingsRuntime": NMRuntimeSettingsCapabilitySnapshot(),
        @"selfCheck": NMSelfCheckSummary(checks),
        @"lifecycle": @{
            @"summary": NMHostLifecycleSummary(),
            @"recent": lifecycle
        },
        @"events": @{
            @"statistics": NMEventStatistics(),
            @"recent": events
        }
    };
}

- (NSData *)JSONData:(NSError **)error {
    return [NSJSONSerialization dataWithJSONObject:[self dictionaryRepresentation]
                                           options:NSJSONWritingPrettyPrinted | NSJSONWritingSortedKeys
                                             error:error];
}

- (NSString *)textReport {
    NSMutableString *text = [NSMutableString string];
    [text appendString:@"NCMEnhance Diagnostic Report\n===========================\n"];
    [text appendFormat:@"Plugin build: %@ | commit: %@\n", NM_BUILD_NUMBER, NM_BUILD_COMMIT];
    [text appendFormat:@"Bundle: %@\nApp: %@ (%@)\niOS: %@\nDevice: %@\n\n",
     self.bundleIdentifier, self.appVersion, self.buildVersion, self.systemVersion, self.deviceModel];

    [text appendString:@"Runtime classes\n"];
    for (NSString *name in [[self.classStates allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
        [text appendFormat:@"- %@: %@\n", name, self.classStates[name]];
    }

    [text appendString:@"\nFeatures\n"];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        BOOL enabled=[self.featureStates[feature.identifier] boolValue];
        [text appendFormat:@"- %@: %@ / %@ · %@\n",feature.identifier,
         enabled ? @"enabled" : @"disabled", NMFeatureAvailabilityTitle(feature.availability),
         NMFeatureStatusText(feature.identifier,enabled,feature.availability)];
    }

    [text appendString:@"\nCompatibility\n"];
    for (NMCapability *capability in NMCompatibilityCapabilities()) {
        [text appendFormat:@"- %@: %@\n", capability.identifier, NMCapabilityStateTitle(capability.state)];
    }

    NSDictionary *fast=NMExperienceFastPathSnapshot();
    NSDictionary *discovery=NMSettingsHostDiscoverySnapshot();
    NSDictionary *visual=NMInterfaceVisualAdapterSnapshot();
    NSDictionary *gesture=NMUniversalSettingsGestureSnapshot();
    NSUInteger classified=[fast[@"classified"] unsignedIntegerValue], cached=[fast[@"cached"] unsignedIntegerValue];
    double cacheRatio=(classified+cached)?((double)cached/(double)(classified+cached)):0.0;
    double bypassRatio=classified?((double)[fast[@"bypass"] unsignedIntegerValue]/(double)classified):0.0;
    [text appendString:@"\nHardening metrics\n"];
    [text appendFormat:@"- fast-path classified=%@ cached=%@ bypass=%@ cacheRatio=%.1f%% bypassRatio=%.1f%%\n",fast[@"classified"]?:@0,fast[@"cached"]?:@0,fast[@"bypass"]?:@0,cacheRatio*100.0,bypassRatio*100.0];
    [text appendFormat:@"- settings discovery rejected=%@ scans=%@ detected=%@ cacheHits=%@\n",discovery[@"gateRejected"]?:@0,discovery[@"hierarchyScans"]?:@0,discovery[@"detected"]?:@0,discovery[@"cacheHits"]?:@0];
    [text appendFormat:@"- visual applied=%@ restored=%@ refreshed=%@\n",visual[@"applied"]?:@0,visual[@"restored"]?:@0,visual[@"refreshed"]?:@0];
    [text appendFormat:@"- gesture scope=%@ installed=%@ opened=%@\n",gesture[@"scope"]?:@"unknown",gesture[@"installed"]?:@0,gesture[@"opened"]?:@0];

    NSDictionary *scope=NMFeatureTestScope(self.featureStates);
    NSArray *active=scope[@"enabled"];
    [text appendFormat:@"\n开关快照：%@（%lu/%@）\n",scope[@"mode"],(unsigned long)active.count,scope[@"total"]];
    if (active.count==1) [text appendFormat:@"单项：%@\n",active.firstObject];
    NSSet *effects=[NSSet setWithArray:@[@"interface.glass_surface",@"interface.floating_shadow",
        @"interface.verified_visual_adapter",@"interface.player_softening"]];
    if ([effects intersectsSet:[NSSet setWithArray:active]] && visual[@"applied"] &&
        [visual[@"applied"] unsignedIntegerValue]==0) {
        [text appendString:@"视觉开关已开启，未记录到应用操作；不能据此判断单项效果。\n"];
    }
    NSArray<NMSelfCheckResult *> *checks=NMRunSelfChecks();
    NSDictionary *selfCheck = NMSelfCheckSummary(checks);
    [text appendString:@"\nSelf check\n"];
    [text appendFormat:@"- passed: %@\n- failed: %@\n- warnings: %@\n",
     selfCheck[@"passed"], selfCheck[@"failed"], selfCheck[@"warnings"]];
    for (NMSelfCheckResult *check in checks) {
        if (check.passed) continue;
        [text appendFormat:@"- [%@] %@ (%@)：%@\n",NMSelfCheckSeverityTitle(check.severity),
         check.title ?: @"未命名",check.identifier ?: @"-",check.detail ?: @"无详细说明"];
    }

    NSDictionary *lifecycle = NMHostLifecycleSummary();
    [text appendString:@"\nHost lifecycle\n"];
    [text appendFormat:@"- total: %@\n", lifecycle[@"total"]];
    for (NMHostLifecycleSnapshot *item in NMHostLifecycleRecent(20)) {
        [text appendFormat:@"- %@ %@ visible=%@ views=%lu\n",
         item.controllerClass, item.event, item.visible ? @"YES" : @"NO",
         (unsigned long)item.descendantViewCount];
    }

    NSDictionary *stats = NMEventStatistics();
    [text appendString:@"\nEvents\n"];
    [text appendFormat:@"- total: %@\n- warning: %@\n- error: %@\n",
     stats[@"total"], stats[@"warning"], stats[@"error"]];
    for (NMEvent *event in NMEventRecent(30)) {
        [text appendFormat:@"- [%@] %@\n", event.category, event.message];
    }
    return text;
}
@end

NSString *NMDiagnosticLogPath(void) {
    return [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-diagnostic.log"];
}
NSString *NMDiagnosticExportDirectory(void) {
    NSString *directory = [NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance-Exports"];
    [[NSFileManager defaultManager] createDirectoryAtPath:directory withIntermediateDirectories:YES attributes:nil error:nil];
    return directory;
}
static NSString *NMDiagnosticTimestamp(void) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.dateFormat = @"yyyyMMdd-HHmmss";
    return [formatter stringFromDate:[NSDate date]];
}
NSString *NMDiagnosticWriteSnapshot(NMDiagnosticSnapshot *snapshot, NSError **error) {
    if (!snapshot) snapshot = [NMDiagnosticSnapshot capture];
    NSData *data = [snapshot JSONData:error];
    if (!data) return nil;
    NSString *path = [NMDiagnosticExportDirectory() stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"NCMEnhance-%@.json", NMDiagnosticTimestamp()]];
    return [data writeToFile:path options:NSDataWritingAtomic error:error] ? path : nil;
}
NSString *NMDiagnosticWriteCombinedReport(NMDiagnosticSnapshot *snapshot, NSError **error) {
    if (!snapshot) snapshot = [NMDiagnosticSnapshot capture];
    NSMutableString *report = [[snapshot textReport] mutableCopy];
    NSString *log = NMDiagnosticReadLog();
    if (log.length) [report appendFormat:@"\nRuntime log\n-----------\n%@", log];
    NSString *path = [NMDiagnosticExportDirectory() stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"NCMEnhance-%@.txt", NMDiagnosticTimestamp()]];
    return [report writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:error] ? path : nil;
}
