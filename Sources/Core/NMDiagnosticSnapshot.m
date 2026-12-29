#import "NMDiagnosticSnapshot.h"
#import "NMNativeSettingsVerificationReport.h"
#import "NMSettingsHome.h"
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
#import "NMVisualPreview.h"
#import "../Features/NMExperienceFastPath.h"
#import "../Features/NMHostSurfaceDiagnostics.h"
#import "../Features/NMSettingsHostAdapter.h"
#import "../Features/NMSettingsEntry.h"
#import "../Settings/NMPanelTheme.h"
#import "../Features/NMUniversalSettingsGesture.h"
#import "NMSettingsModelResolver.h"
#import "NMSettingsSectionContract.h"
#import <UIKit/UIKit.h>
#import <sys/utsname.h>

static NSDictionary *NMPanelConfigurationEvidence(void) {
    NSDictionary *saved=NMPanelThemeSaved();
    return @{@"enabled":@NO,@"legacyEnabled":saved[@"enabled"] ?: @NO,@"presentation":@"native-plain",
        @"sharedWallpaperConfigured":@([saved[@"shared"] isKindOfClass:NSString.class] && [saved[@"shared"] length]>0),
        @"lightWallpaperConfigured":@([saved[@"light"] isKindOfClass:NSString.class] && [saved[@"light"] length]>0),
        @"darkWallpaperConfigured":@([saved[@"dark"] isKindOfClass:NSString.class] && [saved[@"dark"] length]>0),
        @"radius":saved[@"radius"] ?: @0,@"blur":saved[@"blur"] ?: @0,
        @"material":saved[@"material"] ?: @0,@"scope":@"legacy-preferences-read-only"};
}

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
@property(nonatomic,copy,readwrite) NSArray<NSDictionary *> *settingsPageMetrics;
@property(nonatomic,copy,readwrite) NSDictionary *visualSnapshot;
@property(nonatomic,copy) NSDictionary *verificationSnapshot;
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
    snapshot.settingsPageMetrics = [[NMSettingsPageMetrics shared] snapshot];

    NSMutableDictionary *classes = [NSMutableDictionary dictionary];
    for (NSString *name in NMObservedClassNames()) classes[name] = NMClassStateLabel(name);
    snapshot.classStates = classes;

    NSMutableDictionary *features = [NSMutableDictionary dictionary];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        features[feature.identifier] = @(NMFeatureIsEnabled(feature));
    }
    snapshot.featureStates = features;
    // The report can be rendered later. Keep verification, switch state and
    // measured effects together instead of reading a second live UI state.
    snapshot.verificationSnapshot = NMInterfaceVerificationSnapshot();
    snapshot.visualSnapshot = NMInterfaceVisualAdapterSnapshot();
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
    NSDictionary *requests=NMEffectiveFeatureRequests(self.featureStates,self.visualSnapshot[@"preview"]);
    NSMutableDictionary *featureStatus=[NSMutableDictionary dictionary];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        BOOL enabled=[self.featureStates[feature.identifier] boolValue];
        featureStatus[feature.identifier]=NMFeatureStatusWithVisualSnapshot(feature.identifier,enabled,feature.availability,self.visualSnapshot);
    }
    NMNativeMutationPlan *mutationPlan=NMBuildNativeMutationPlan(NMSettingsContractProfileForCurrentRuntime());
    return @{
        @"schema": @24,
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
        @"savedFeatureScope": NMFeatureTestScope(self.featureStates),
        @"effectiveFeatureRequests": requests,
        @"featureTestScope": NMFeatureTestScope(requests),
        @"visualPreviewActive": self.visualSnapshot[@"preview"][@"active"] ?: @NO,
        @"diagnosticLog": NMDiagnosticLogStatistics(),
        @"settingsPageMetrics": self.settingsPageMetrics ?: @[],
        @"featureStatus": featureStatus,
        @"experiencePolicy": NMExperienceSurfacePolicySnapshot() ?: @{},
        @"experienceSuppression": NMExperienceSuppressionStatistics() ?: @{},
        @"experienceSuppressionEngine": [[NMExperienceSuppressionEngine sharedEngine] snapshot] ?: @{},
        @"experienceClassCoverage": NMExperienceClassCoverageSnapshot() ?: @{},
        @"experienceFastPath": NMExperienceFastPathSnapshot() ?: @{},
        @"interfaceComponentContract": NMInterfaceComponentContractSnapshot() ?: @{},
        @"interfaceVerification": self.verificationSnapshot ?: @{},
        @"interfaceVisualAdapter": self.visualSnapshot ?: @{},
        @"hostSurfaceDiagnostics": NMHostSurfaceDiagnosticsSnapshot() ?: @{},
        @"compatibility": NMCompatibilityMatrixSnapshot(),
        @"compatibilityReport": [[NMCompatibilityReport capture] dictionaryRepresentation] ?: @{},
        @"settingsContracts": NMSettingsContractSnapshot() ?: @{},
        @"settingsContractValidation": NMSettingsContractValidationSnapshot() ?: @{},
        @"settingsRuntimeInventory": NMSettingsRuntimeInventorySummary() ?: @{},
        @"settingsHostDiscovery": NMSettingsHostDiscoverySnapshot() ?: @{},
        @"settingsInline": NMSettingsInlineSnapshot(),
        @"panelAppearance": NMPanelConfigurationEvidence(),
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
         NMFeatureStatusWithVisualSnapshot(feature.identifier,enabled,feature.availability,self.visualSnapshot)];
    }

    [text appendString:@"\nCompatibility\n"];
    for (NMCapability *capability in NMCompatibilityCapabilities()) {
        [text appendFormat:@"- %@: %@\n", capability.identifier, NMCapabilityStateTitle(capability.state)];
    }

    NSDictionary *fast=NMExperienceFastPathSnapshot();
    NSDictionary *discovery=NMSettingsHostDiscoverySnapshot();
    NSDictionary *visual=self.visualSnapshot;
    NSDictionary *gesture=NMUniversalSettingsGestureSnapshot();
    NSUInteger classified=[fast[@"classified"] unsignedIntegerValue], cached=[fast[@"cached"] unsignedIntegerValue];
    double cacheRatio=(classified+cached)?((double)cached/(double)(classified+cached)):0.0;
    double bypassRatio=classified?((double)[fast[@"bypass"] unsignedIntegerValue]/(double)classified):0.0;
    [text appendString:@"\nHardening metrics\n"];
    NSDictionary *io=NMDiagnosticLogStatistics();
    [text appendFormat:@"- 日志（采集时）：收到 %@，已写入 %@，待写 %@，队列丢弃 %@，写入失败 %@，批次 %@\n",
        io[@"accepted"],io[@"written"],io[@"pending"],io[@"dropped"],io[@"failed"],io[@"batches"]];
    [text appendFormat:@"- fast-path classified=%@ cached=%@ bypass=%@ cacheRatio=%.1f%% bypassRatio=%.1f%%\n",fast[@"classified"]?:@0,fast[@"cached"]?:@0,fast[@"bypass"]?:@0,cacheRatio*100.0,bypassRatio*100.0];
    [text appendFormat:@"- settings discovery rejected=%@ scans=%@ detected=%@ cacheHits=%@\n",discovery[@"gateRejected"]?:@0,discovery[@"hierarchyScans"]?:@0,discovery[@"detected"]?:@0,discovery[@"cacheHits"]?:@0];
    NSDictionary *inlineState=NMSettingsInlineSnapshot(), *sample=inlineState[@"lastSample"];
    [text appendFormat:@"- RN entry everMounted=%@ attached=%@ inWindow=%@ mounts=%@ detaches=%@ fontSampled=%@ geometrySampled=%@ arrowSampled=%@ visited=%@ texts=%@ limited=%@ source=%@ row=%@\n",
        inlineState[@"everMounted"] ?: @NO,inlineState[@"attached"] ?: @NO,inlineState[@"inWindow"] ?: @NO,
        inlineState[@"mountCount"] ?: @0,inlineState[@"detachCount"] ?: @0,sample[@"fontSampled"] ?: @NO,
        sample[@"geometrySampled"] ?: @NO,sample[@"arrowSampled"] ?: @NO,sample[@"visitedNodes"] ?: @0,
        sample[@"textCandidates"] ?: @0,sample[@"limited"] ?: @NO,sample[@"sourceClass"] ?: @"",sample[@"rowClass"] ?: @""];
    NSDictionary *panel=NMPanelConfigurationEvidence();
    [text appendFormat:@"- 插件面板：原生平铺列表（旧主题和壁纸配置不再应用；历史开关=%@）\n",panel[@"legacyEnabled"]];
    if ([visual[@"liveAvailable"] boolValue]) {
        [text appendFormat:@"- visual applied=%@ restored=%@ refreshed=%@ pending=%@ standbyLimitHits=%@\n",
            visual[@"applied"],visual[@"restored"],visual[@"refreshed"],
            visual[@"refreshPending"],visual[@"standbyLimitHits"]];
        [text appendFormat:@"- visual restoreReasons=%@ restoreClasses=%@\n",
            visual[@"restoreReasons"] ?: @{},visual[@"restoreClasses"] ?: @{}];
        [text appendFormat:@"- visual cornerAttachDeferred=%@ cancelled=%@ batches=%@ overflow=%@\n",
            visual[@"cornerAttachDeferred"] ?: @0,visual[@"cornerAttachCancelled"] ?: @0,
            visual[@"cornerAttachBatches"] ?: @0,visual[@"cornerAttachOverflow"] ?: @0];
        [text appendFormat:@"- visual stablePasses=%@ conflictPauses=%@\n",
            visual[@"stablePasses"] ?: @0,visual[@"conflictPauses"] ?: @0];
        [text appendFormat:@"- visual policyChecks=%@ reusedLayouts=%@\n",
            visual[@"policyChecks"] ?: @0,visual[@"reusedLayouts"] ?: @0];
        [text appendFormat:@"- bars homeBarReady=%@ nativeGlassMounted=%@ blurMounted=%@\n",
            visual[@"homeBarReady"] ?: @0,visual[@"nativeGlassMounted"] ?: @0,visual[@"blurMounted"] ?: @0];
        [text appendFormat:@"- homeBarGeometry (historical mount, not live proof) %@\n",visual[@"lastHomeBarGeometry"] ?: @{}];
        [text appendFormat:@"- hostMatch passes=%@ lastViews=%@ limitHits=%@\n",
            visual[@"hostPasses"] ?: @0,visual[@"hostNodes"] ?: @0,visual[@"hostLimitHits"] ?: @0];
        for (NSString *check in visual[@"hostContainers"][@"checks"])
            [text appendFormat:@"- hostMatch %@\n",check];
        NSDictionary *surfaces=NMHostSurfaceDiagnosticsSnapshot();
        NSUInteger emitted=0;
        for (NSString *sample in surfaces[@"samples"]) {
            if (emitted>=16) break;
            if (![sample hasPrefix:@"miniCandidate:"] && ![sample hasPrefix:@"tabContainer:"] &&
                ![sample hasPrefix:@"playbar:"] && ![sample hasPrefix:@"tab:"]) continue;
            [text appendFormat:@"- observed %@ count=%@\n",sample,surfaces[@"counts"][sample] ?: @0];
            emitted++;
        }
        NSDictionary *strong=visual[@"strongGlass"];
        if ([strong[@"requested"] count] || [strong[@"applied"] count]) {
            [text appendFormat:@"- strongGlass strategy=%@ passes=%@ budgetHits=%@ conflicts=%@ lastMS=%@ maxMS=%@ renderer=%@\n",
                strong[@"strategy"],strong[@"passes"],strong[@"budgetHits"],strong[@"conflicts"],
                strong[@"lastMilliseconds"],strong[@"maxMilliseconds"],strong[@"renderer"]];
            [text appendFormat:@"- strongGlass scanMS=%@ renderMS=%@ clippedBranches=%@\n",
                strong[@"lastScanMilliseconds"] ?: @0,strong[@"lastRenderMilliseconds"] ?: @0,
                strong[@"clippedBranches"] ?: @0];
            NSDictionary *lastHost=strong[@"lastHostPass"];
            if ([lastHost count])
                [text appendFormat:@"- strongGlass lastHost uptime=%@ matched=%@ mounted=%@ native=%@\n",
                    lastHost[@"uptime"],lastHost[@"matched"],lastHost[@"mounted"],lastHost[@"native"]];
            if ([lastHost[@"buttons"] count])
                [text appendFormat:@"- automatic buttons native=%@ semantic=%@ otherControls=%@ otherAccessible=%@ eligible=%@ notApplied=%@ mounted=%@\n",
                    lastHost[@"buttons"][@"native"] ?: @0,lastHost[@"buttons"][@"semantic"] ?: @0,
                    lastHost[@"buttons"][@"otherControl"] ?: @0,lastHost[@"buttons"][@"otherAccessible"] ?: @0,
                    lastHost[@"buttons"][@"eligible"] ?: @0,lastHost[@"buttons"][@"notApplied"] ?: @0,
                    lastHost[@"mounted"][@"buttons"] ?: @0];
            [text appendFormat:@"- strongGlass rescuedStableCandidates=%@ reusedMounts=%@ deferredTimerPasses=%@ timeBudgetHits=%@ pruned=%@\n",
                strong[@"rescuedStableCandidates"] ?: @0,strong[@"reusedMounts"] ?: @0,strong[@"deferredTimerPasses"] ?: @0,
                strong[@"timeBudgetHits"] ?: @0,strong[@"prunedBeforeEnqueue"] ?: @0];
            [text appendFormat:@"- strongGlass restoreReasons=%@ staleCandidates=%@ skippedGeometry=%@ skippedRims=%@\n",
                strong[@"restoreReasons"] ?: @{},strong[@"staleCandidates"] ?: @0,
                strong[@"unchangedGeometry"] ?: @0,strong[@"unchangedRims"] ?: @0];
            NSDictionary *hostRolePass=strong[@"lastHostRolePass"];
            for (NSString *role in [[hostRolePass allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
                NSDictionary *entry=hostRolePass[role];
                [text appendFormat:@"- strongGlass previousMatchingHost %@ uptime=%@ matched=%@ mounted=%@ native=%@ nodes=%@ limited=%@\n",
                    role,entry[@"uptime"],entry[@"matched"],entry[@"mounted"],entry[@"native"],
                    entry[@"nodes"],entry[@"limited"]];
            }
            NSDictionary *roleEvidence=strong[@"lastRoleEvidence"];
            for (NSString *role in [[roleEvidence allKeys] sortedArrayUsingSelector:@selector(compare:)]) {
                NSDictionary *entry=roleEvidence[role];
                [text appendFormat:@"- strongGlass observed %@ uptime=%@ limited=%@ classes=%@\n",
                    role,entry[@"uptime"],entry[@"limited"],entry[@"classes"]];
            }
            for (NSString *role in [[strong[@"requested"] allKeys] sortedArrayUsingSelector:@selector(compare:)])
                [text appendFormat:@"- strongGlass %@ matched=%@ mounted=%@ applied=%@ restored=%@ lastClass=%@\n",
                    role,strong[@"lastPass"][@"matched"][role] ?: @0,strong[@"active"][role] ?: @0,
                    strong[@"applied"][role] ?: @0,strong[@"restored"][role] ?: @0,strong[@"lastTarget"][role] ?: @"none"];
        }
        if ([visual[@"barMaterials"] length])
            [text appendFormat:@"- barMaterials %@\n",visual[@"barMaterials"]];
        for (NSString *detail in visual[@"barMaterialDetails"])
            [text appendFormat:@"- %@\n",detail];
    } else [text appendString:@"- visual: 未采集当前界面状态\n"];
    [text appendFormat:@"- gesture scope=%@ installed=%@ opened=%@\n",gesture[@"scope"]?:@"unknown",gesture[@"installed"]?:@0,gesture[@"opened"]?:@0];

    if (self.settingsPageMetrics.count) {
        [text appendString:@"\n插件设置页（本次运行，最近 / 最长耗时；显示含转场，不是掉帧统计）\n"];
        for (NSDictionary *page in self.settingsPageMetrics) {
            [text appendFormat:@"- %@：%@\n",page[@"title"],[NMSettingsPageMetrics detailForPage:page]];
        }
    }
    NSDictionary *scope=NMFeatureTestScope(self.featureStates);
    NSArray *active=scope[@"enabled"];
    [text appendFormat:@"\n已保存的开关（不含临时预览）：%@（%lu/%@）\n",
        scope[@"mode"],(unsigned long)active.count,scope[@"total"]];
    if (active.count==1) [text appendFormat:@"单项：%@\n",active.firstObject];
    NSDictionary *preview=visual[@"preview"];
    if (preview.count) {
        NMFeatureDescriptor *target=NMFeatureWithIdentifier(preview[@"identifier"]);
        [text appendFormat:@"视觉预览：%@ · %@ · %@/%@ 秒\n%@\n",
            target.title ?: preview[@"identifier"],NMVisualPreviewEndText(preview),
            preview[@"elapsedSeconds"],preview[@"durationSeconds"],NMVisualPreviewResultText(preview)];
        if ([preview[@"active"] boolValue]) {
            NSDictionary *actual=NMFeatureTestScope(NMEffectiveFeatureRequests(self.featureStates,preview));
            [text appendFormat:@"预览期间请求：%@ · %@（非视觉功能不变）\n",
                actual[@"mode"],[actual[@"enabled"] componentsJoinedByString:@"、"]];
        }
    }
    NSDictionary *counts=visual[@"applicationsByFeature"];
    NSDictionary *strong=visual[@"strongGlass"];
    NSDictionary *strongHost=strong[@"lastHostPass"];
    BOOL strongStrategy=[strong[@"strategy"] boolValue];
    BOOL independentHome=[strong[@"requested"][@"tab"] boolValue];
    BOOL previewActive=[preview[@"active"] boolValue];
    if (counts.count || [strong[@"requested"] count]) {
        [text appendString:@"\n视觉效果（采集时挂载不代表屏幕可见）\n"];
        if (independentHome || strongStrategy || [strong[@"requested"][@"player"] boolValue])
            [text appendFormat:@"- 渲染归属：强兼与传统适配器独立统计；当前扫描场景=%@；最近宿主扫描=%@。宿主记录是历史证据，不代表当前屏幕。\n",
                strong[@"lastPass"][@"scene"] ?: @"未采样",strongHost[@"uptime"] ?: @"未采样"];
    }
    if (independentHome) [text appendString:@"- 首页底栏：独立适配已请求，不依赖高级强兼开关。\n"];
    for (NMFeatureDescriptor *feature in NMAllFeatures()) {
        NSNumber *count=counts[feature.identifier];
        NSDictionary *live=visual[@"liveByFeature"][feature.identifier];
        if (!count || !live) continue;
        BOOL enabled=[self.featureStates[feature.identifier] boolValue];
        NSString *role=nil;
        if (independentHome && [feature.identifier isEqual:@"interface.tab_glass"]) role=@"tab";
        else if (strongStrategy && [feature.identifier isEqual:@"interface.playbar_glass"]) role=@"playbar";
        else if ([strong[@"requested"][@"player"] boolValue] &&
                 [feature.identifier isEqual:@"interface.player_softening"]) role=@"player";
        if (role && !previewActive && enabled) {
            BOOL sampled=[strongHost count]>0;
            [text appendFormat:@"- %@：保存开关开启，强兼渲染，当前挂载 %@，最近宿主识别 %@、挂载 %@、原生材质 %@，累计应用 %@ 次、恢复 %@ 次（传统统计不适用）\n",
                feature.title,strong[@"active"][role] ?: @0,
                sampled ? (strongHost[@"matched"][role] ?: @0) : @"未采样",
                sampled ? (strongHost[@"mounted"][role] ?: @0) : @"未采样",
                sampled ? (strongHost[@"native"][role] ?: @0) : @"未采样",
                strong[@"applied"][role] ?: @0,strong[@"restored"][role] ?: @0];
            NSDictionary *positive=strong[@"lastHostRolePass"][role];
            if (positive.count) [text appendFormat:@"  最近该角色正向采样：uptime=%@ 识别=%@ 挂载=%@ 原生=%@ 扫描受限=%@（历史，不代表当前屏幕）\n",
                positive[@"uptime"],positive[@"matched"],positive[@"mounted"],positive[@"native"],positive[@"limited"]];
            continue;
        }
        [text appendFormat:@"- %@：保存开关%@，手动确认 %@ 类，自动识别 %@ 个，连接 %@，尺寸受限 %@，挂载 %@，冲突暂停 %@，累计应用 %@ 次\n",
            feature.title,enabled ? @"开启" : @"关闭",live[@"approvedClasses"],live[@"automatic"] ?: @0,live[@"attached"],
            live[@"sizeBlocked"],live[@"mounted"],live[@"paused"],count];
    }
    NSArray<NMSelfCheckResult *> *checks=NMRunSelfChecks();
    NSDictionary *selfCheck = NMSelfCheckSummary(checks);
    [text appendString:@"\nSelf check\n"];
    [text appendFormat:@"- passed: %@\n- failed: %@\n- warnings: %@\n- informationalUnavailable: %@\n",
     selfCheck[@"passed"], selfCheck[@"failed"], selfCheck[@"warnings"], selfCheck[@"informationalUnavailable"] ?: @0];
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

NSString *NMDiagnosticWriteSnapshot(NMDiagnosticSnapshot *snapshot, NSError **error) {
    if (!snapshot) snapshot=[NMDiagnosticSnapshot capture];
    return NMDiagnosticWriteJSONFile([snapshot dictionaryRepresentation],NO,error).path;
}
NSString *NMDiagnosticWriteCombinedReport(NMDiagnosticSnapshot *snapshot, NSError **error) {
    if (!snapshot) snapshot=[NMDiagnosticSnapshot capture];
    return NMDiagnosticWriteFullReport([snapshot textReport],
        NMDiagnosticDetachedJSON([snapshot dictionaryRepresentation]),
        NMDiagnosticDetachedJSON(NMNativeSettingsMinimalVerificationReport()),error).path;
}
