#import "NMNativeSettingsBridge.h"
#import "NMNativeSettingsBridgeEvidence.h"
#import "NMNativeSettingsMutationExecutor.h"
#import "../Core/NMNativeSettingsTransaction.h"
#import "../Core/NMSettingsReadiness.h"
#import "../Core/NMEventStore.h"
#import "../Core/NMRuntimeFingerprint.h"
#import "../Core/NMSettingsContractRegistry.h"
#import "../Core/NMRuntimeCompatibilityBaseline.h"

@interface NMNativeSettingsBridgeDecision ()
@property(nonatomic,assign,readwrite) NMNativeSettingsBridgeState state;
@property(nonatomic,assign,readwrite) BOOL mayConstructNativeCell;
@property(nonatomic,assign,readwrite) BOOL mayMutateNativeSections;
@property(nonatomic,assign,readwrite) BOOL shouldUseFallback;
@property(nonatomic,copy,readwrite) NSString *reason;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *evidence;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *blockers;
@end

@implementation NMNativeSettingsBridgeDecision
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"state": NMNativeSettingsBridgeStateTitle(self.state),
        @"mayConstructNativeCell": @(self.mayConstructNativeCell),
        @"mayMutateNativeSections": @(self.mayMutateNativeSections),
        @"shouldUseFallback": @(self.shouldUseFallback),
        @"reason": self.reason ?: @"",
        @"evidence": self.evidence ?: @[],
        @"blockers": self.blockers ?: @[]
    };
}
@end

@interface NMNativeSettingsBridge ()
@property(nonatomic,copy) NSString *verifiedInitializer;
@property(nonatomic,copy) NSString *verifiedCellClass;
@property(nonatomic,copy) NSString *verifiedModelClass;
@property(nonatomic,copy) NSString *verifiedSectionMutationSelector;
@property(nonatomic,copy) NSDictionary *lastDecision;
@property(nonatomic,copy) NSDictionary *lastReadiness;
@end

@implementation NMNativeSettingsBridge

+ (instancetype)sharedBridge {
    static NMNativeSettingsBridge *bridge;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{ bridge=[NMNativeSettingsBridge new]; });
    return bridge;
}

- (NMNativeSettingsBridgeState)bridgeStateForReadiness:(NMSettingsReadinessState)state {
    switch(state) {
        case NMSettingsReadinessStateUnavailable: return NMNativeSettingsBridgeStateUnavailable;
        case NMSettingsReadinessStateObserving: return NMNativeSettingsBridgeStateObserving;
        case NMSettingsReadinessStateCandidate: return NMNativeSettingsBridgeStateCandidate;
        case NMSettingsReadinessStateBlocked: return NMNativeSettingsBridgeStateBlocked;
        case NMSettingsReadinessStateVerified: return NMNativeSettingsBridgeStateVerified;
    }
    return NMNativeSettingsBridgeStateBlocked;
}

- (NSString *)reasonForReadiness:(NMSettingsReadinessReport *)readiness {
    if(readiness.readyForNativeInsertion)
        return @"host, cell, model, section and ABI contracts are explicitly verified";
    if(readiness.readyForCellConstruction)
        return @"native cell construction is verified; section mutation remains gated";
    switch(readiness.state) {
        case NMSettingsReadinessStateUnavailable:
            return @"NetEase settings host is unavailable";
        case NMSettingsReadinessStateBlocked:
            return @"required NetEase settings runtime evidence is missing";
        case NMSettingsReadinessStateCandidate:
            return @"native components are observed but one or more invocation contracts remain unverified";
        case NMSettingsReadinessStateObserving:
            return @"collecting runtime evidence for the current NetEase settings implementation";
        case NMSettingsReadinessStateVerified:
            return @"native insertion contract verified";
    }
    return @"native settings bridge state is unknown";
}

- (void)recordReadinessEvidence:(NMSettingsReadinessReport *)readiness {
    NSDictionary *snapshot=[readiness dictionaryRepresentation];
    NMRecordSettingsBridgeEvidence(@"readiness",
                                   readiness.hostClass,
                                   @"",
                                   @"",
                                   snapshot);
    for(NSString *entry in readiness.evidence) {
        NMRecordSettingsBridgeEvidence(@"readiness.evidence",
                                       readiness.hostClass,
                                       @"",
                                       @"",
                                       @{@"message":entry});
    }
    for(NSString *entry in readiness.blockers) {
        NMRecordSettingsBridgeEvidence(@"readiness.blocker",
                                       readiness.hostClass,
                                       @"",
                                       @"",
                                       @{@"message":entry});
    }
}

- (NMNativeSettingsBridgeDecision *)evaluateHost:(UIViewController *)host {
    NMSettingsReadinessReport *readiness=
        NMEvaluateSettingsReadiness(host,
                                    self.verifiedInitializer,
                                    self.verifiedCellClass,
                                    self.verifiedModelClass,
                                    self.verifiedSectionMutationSelector);

    NMNativeSettingsBridgeDecision *decision=[NMNativeSettingsBridgeDecision new];
    decision.state=[self bridgeStateForReadiness:readiness.state];
    decision.mayConstructNativeCell=readiness.readyForCellConstruction;
    decision.mayMutateNativeSections=readiness.readyForNativeInsertion;
    decision.shouldUseFallback=!readiness.readyForNativeInsertion;
    decision.reason=[self reasonForReadiness:readiness];
    decision.evidence=readiness.evidence ?: @[];
    decision.blockers=readiness.blockers ?: @[];

    self.lastReadiness=[readiness dictionaryRepresentation];
    self.lastDecision=[decision dictionaryRepresentation];
    [self recordReadinessEvidence:readiness];

    NMEventLevel level=decision.state==NMNativeSettingsBridgeStateBlocked
        ? NMEventLevelWarning : NMEventLevelInfo;
    NMEventRecord(level,
                  @"settings.bridge",
                  @"native settings readiness evaluated",
                  @{@"decision":self.lastDecision ?: @{},
                    @"readiness":self.lastReadiness ?: @{}});
    return decision;
}

- (BOOL)attachToHostIfVerified:(UIViewController *)host {
    NMNativeSettingsBridgeDecision *decision=[self evaluateHost:host];
    if(!decision.mayMutateNativeSections) {
        NMEventRecord(NMEventLevelInfo,
                      @"settings.bridge",
                      @"native insertion skipped; safe fallback retained",
                      [decision dictionaryRepresentation]);
        return NO;
    }

    NMNativeSettingsTransaction *transaction=[[NMNativeSettingsTransaction alloc]initWithHost:host];
    NSError *prepareError=nil;
    if(![transaction prepareWithError:&prepareError]) {
        NMEventRecord(NMEventLevelWarning,@"settings.bridge",@"native transaction preparation rejected",
                      @{@"decision":[decision dictionaryRepresentation],
                        @"transaction":[transaction dictionaryRepresentation]});
        return NO;
    }
    NSError *executionError=nil;
    BOOL executed=[[NMNativeSettingsMutationExecutor sharedExecutor] executeForHost:host
                                                                        transaction:transaction
                                                                              error:&executionError];
    if(!executed) {
        NMEventRecord(NMEventLevelInfo,@"settings.bridge",@"mutation executor retained safe fallback",
                      @{@"decision":[decision dictionaryRepresentation],
                        @"transaction":[transaction dictionaryRepresentation],
                        @"executor":[[NMNativeSettingsMutationExecutor sharedExecutor] diagnosticSnapshot]});
    }
    return executed;
}

- (void)recordVerifiedInitializer:(NSString *)selector
                        cellClass:(NSString *)cellClass
                       modelClass:(NSString *)modelClass {
    if(!selector.length || !cellClass.length || !modelClass.length) return;
    self.verifiedInitializer=[selector copy];
    self.verifiedCellClass=[cellClass copy];
    self.verifiedModelClass=[modelClass copy];
    if(self.verifiedSectionMutationSelector.length) {
        NMRegisterVerifiedSettingsContract(NMCaptureRuntimeFingerprint(),
                                           self.verifiedInitializer,
                                           self.verifiedCellClass,
                                           self.verifiedModelClass,
                                           self.verifiedSectionMutationSelector);
        NMCaptureCurrentRuntimeBaseline();
    }
    NMRecordSettingsBridgeEvidence(@"verified.initializer",
                                   cellClass,
                                   selector,
                                   @"",
                                   @{@"modelClass":modelClass});
}

- (void)recordVerifiedSectionMutationSelector:(NSString *)selector {
    if(!selector.length) return;
    self.verifiedSectionMutationSelector=[selector copy];
    if(self.verifiedInitializer.length && self.verifiedCellClass.length && self.verifiedModelClass.length) {
        NMRegisterVerifiedSettingsContract(NMCaptureRuntimeFingerprint(),
                                           self.verifiedInitializer,
                                           self.verifiedCellClass,
                                           self.verifiedModelClass,
                                           self.verifiedSectionMutationSelector);
        NMCaptureCurrentRuntimeBaseline();
    }
    NMRecordSettingsBridgeEvidence(@"verified.section",
                                   @"",
                                   selector,
                                   @"",
                                   @{});
}

- (NSDictionary *)diagnosticSnapshot {
    return @{
        @"verifiedInitializer": self.verifiedInitializer ?: @"",
        @"verifiedCellClass": self.verifiedCellClass ?: @"",
        @"verifiedModelClass": self.verifiedModelClass ?: @"",
        @"verifiedSectionMutationSelector": self.verifiedSectionMutationSelector ?: @"",
        @"lastDecision": self.lastDecision ?: @{},
        @"lastReadiness": self.lastReadiness ?: @{},
        @"runtimeFingerprint": [NMCaptureRuntimeFingerprint() dictionaryRepresentation] ?: @{},
        @"verifiedRuntimeProfile": NMSettingsContractProfileForCurrentRuntime() ? [NMSettingsContractProfileForCurrentRuntime() dictionaryRepresentation] : @{},
        @"runtimeMatchesBaseline": @(NMCurrentRuntimeMatchesBaseline()),
        @"transaction": NMNativeSettingsTransactionSummary() ?: @{},
        @"mutationExecutor": [[NMNativeSettingsMutationExecutor sharedExecutor] diagnosticSnapshot] ?: @{},
        @"mutationImplementationEnabled": @YES
    };
}
@end

NSString *NMNativeSettingsBridgeStateTitle(NMNativeSettingsBridgeState state) {
    switch(state) {
        case NMNativeSettingsBridgeStateUnavailable:return @"Unavailable";
        case NMNativeSettingsBridgeStateObserving:return @"Observing";
        case NMNativeSettingsBridgeStateCandidate:return @"Candidate";
        case NMNativeSettingsBridgeStateVerified:return @"Verified";
        case NMNativeSettingsBridgeStateBlocked:return @"Blocked";
    }
    return @"Unknown";
}
