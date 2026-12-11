#import "NMSettingsReadiness.h"
#import "NMRuntimeIntrospection.h"
#import "NMSettingsContractValidator.h"
#import "NMSettingsModelResolver.h"
#import "NMSettingsSectionContract.h"
#import "NMSettingsRuntimeDrift.h"
#import "NMRuntimeFingerprint.h"
#import "NMSettingsContractRegistry.h"
#import "../Features/NMNativeSettingsProbe.h"

@interface NMSettingsReadinessReport ()
@property(nonatomic,assign,readwrite) NMSettingsReadinessState state;
@property(nonatomic,copy,readwrite) NSString *hostClass;
@property(nonatomic,assign,readwrite) BOOL knownHost;
@property(nonatomic,assign,readwrite) BOOL listContainerObserved;
@property(nonatomic,assign,readwrite) BOOL nativeCellObserved;
@property(nonatomic,assign,readwrite) BOOL modelObserved;
@property(nonatomic,assign,readwrite) BOOL sectionContractObserved;
@property(nonatomic,assign,readwrite) BOOL initializerABICompatible;
@property(nonatomic,assign,readwrite) BOOL configurationABICompatible;
@property(nonatomic,assign,readwrite) BOOL modelConstructionVerified;
@property(nonatomic,assign,readwrite) BOOL sectionMutationVerified;
@property(nonatomic,assign,readwrite) BOOL runtimeDriftDetected;
@property(nonatomic,assign,readwrite) BOOL highRiskRuntimeDrift;
@property(nonatomic,assign,readwrite) BOOL fingerprintComplete;
@property(nonatomic,assign,readwrite) BOOL verifiedProfileMatched;
@property(nonatomic,assign,readwrite) BOOL readyForCellConstruction;
@property(nonatomic,assign,readwrite) BOOL readyForNativeInsertion;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *evidence;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *blockers;
@property(nonatomic,copy,readwrite) NSDictionary *components;
@end

@implementation NMSettingsReadinessReport
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"state": NMSettingsReadinessStateTitle(self.state),
        @"hostClass": self.hostClass ?: @"",
        @"knownHost": @(self.knownHost),
        @"listContainerObserved": @(self.listContainerObserved),
        @"nativeCellObserved": @(self.nativeCellObserved),
        @"modelObserved": @(self.modelObserved),
        @"sectionContractObserved": @(self.sectionContractObserved),
        @"initializerABICompatible": @(self.initializerABICompatible),
        @"configurationABICompatible": @(self.configurationABICompatible),
        @"modelConstructionVerified": @(self.modelConstructionVerified),
        @"sectionMutationVerified": @(self.sectionMutationVerified),
        @"runtimeDriftDetected": @(self.runtimeDriftDetected),
        @"highRiskRuntimeDrift": @(self.highRiskRuntimeDrift),
        @"fingerprintComplete": @(self.fingerprintComplete),
        @"verifiedProfileMatched": @(self.verifiedProfileMatched),
        @"readyForCellConstruction": @(self.readyForCellConstruction),
        @"readyForNativeInsertion": @(self.readyForNativeInsertion),
        @"evidence": self.evidence ?: @[],
        @"blockers": self.blockers ?: @[],
        @"components": self.components ?: @{}
    };
}
@end

static BOOL NMHostMatchesKnownSettingsClass(UIViewController *host) {
    if(!host) return NO;
    for(NSString *name in NMRuntimeClassCandidatesForSettings()) {
        Class cls=NSClassFromString(name);
        if(cls && [host isKindOfClass:cls]) return YES;
    }
    return NO;
}

static BOOL NMVisibleCellMatchesKnownClass(NSArray<NSString *> *visibleCells) {
    for(NSString *visible in visibleCells) {
        for(NSString *candidate in NMRuntimeClassCandidatesForSettingsCell()) {
            Class cls=NSClassFromString(candidate);
            if(cls && [visible isEqualToString:NSStringFromClass(cls)]) return YES;
        }
        NSString *lower=visible.lowercaseString;
        if([lower containsString:@"setting"] && [lower containsString:@"cell"]) return YES;
    }
    return NO;
}

static BOOL NMHasCompatibleMethod(NSArray<NMSettingsMethodValidation *> *methods) {
    for(NMSettingsMethodValidation *method in methods)
        if(method.state==NMSettingsValidationStateCompatible) return YES;
    return NO;
}

NMSettingsReadinessReport *NMEvaluateSettingsReadiness(UIViewController *host,
                                                        NSString *verifiedInitializer,
                                                        NSString *verifiedCellClass,
                                                        NSString *verifiedModelClass,
                                                        NSString *verifiedSectionMutationSelector) {
    NMSettingsReadinessReport *report=[NMSettingsReadinessReport new];
    NSMutableArray *evidence=[NSMutableArray array];
    NSMutableArray *blockers=[NSMutableArray array];

    report.hostClass=host ? NSStringFromClass(host.class) : @"";
    report.knownHost=NMHostMatchesKnownSettingsClass(host);
    if(report.knownHost) [evidence addObject:[NSString stringWithFormat:@"knownHost=%@",report.hostClass]];
    else [blockers addObject:@"host does not match a resolved NetEase settings controller"];

    NMNativeSettingsProbeResult *probe=NMProbeNativeSettingsHost(host);
    report.listContainerObserved=probe.hasTableView || probe.hasCollectionView;
    report.nativeCellObserved=NMVisibleCellMatchesKnownClass(probe.visibleCellClasses);
    if(report.listContainerObserved) [evidence addObject:@"settings list container observed"];
    else [blockers addObject:@"settings table/collection container not observed"];
    if(report.nativeCellObserved) [evidence addObject:@"native settings cell observed in visible hierarchy"];
    else [blockers addObject:@"native settings cell has not been observed in visible hierarchy"];

    NMSettingsContractValidationResult *cell=NMValidateSettingsContractRole(@"arrowCell");
    report.initializerABICompatible=NMHasCompatibleMethod(cell.initializers);
    report.configurationABICompatible=NMHasCompatibleMethod(cell.configurationMethods);
    if(report.initializerABICompatible) [evidence addObject:@"cell initializer Objective-C ABI candidate observed"];
    else [blockers addObject:@"no compatible cell initializer ABI observed"];
    if(report.configurationABICompatible) [evidence addObject:@"cell configuration ABI candidate observed"];
    else [blockers addObject:@"no compatible cell configuration ABI observed"];

    NMSettingsModelResolution *models=NMResolveSettingsModels();
    report.modelObserved=models.mayObserve;
    report.modelConstructionVerified=
        verifiedModelClass.length>0 &&
        [models.availableClasses containsObject:verifiedModelClass] &&
        verifiedInitializer.length>0 &&
        verifiedCellClass.length>0;
    if(report.modelObserved) [evidence addObject:[NSString stringWithFormat:@"modelClasses=%lu",(unsigned long)models.availableClasses.count]];
    else [blockers addObject:@"no known NetEase settings model observed"];
    if(report.modelConstructionVerified) [evidence addObject:@"model/cell initializer contract explicitly verified"];
    else [blockers addObject:@"model construction contract is not explicitly verified"];

    NMSettingsSectionContract *section=NMResolveSettingsSectionContract();
    report.sectionContractObserved=section.mayObserve;
    report.sectionMutationVerified=
        verifiedSectionMutationSelector.length>0 &&
        [section.mutationSelectors containsObject:verifiedSectionMutationSelector];
    if(report.sectionContractObserved) [evidence addObject:@"section/data-source contract observed"];
    else [blockers addObject:@"section/data-source contract not observed"];
    if(report.sectionMutationVerified) [evidence addObject:@"section mutation selector explicitly verified"];
    else [blockers addObject:@"section mutation selector is not explicitly verified"];

    NSDictionary *drift=NMSettingsRuntimeDriftSummary();
    NSString *driftSeverity=[drift[@"severity"] description] ?: @"none";
    report.runtimeDriftDetected=[drift[@"available"] boolValue] && ![driftSeverity isEqualToString:@"none"];
    report.highRiskRuntimeDrift=[drift[@"available"] boolValue] && [driftSeverity isEqualToString:@"high"];
    if(report.highRiskRuntimeDrift) {
        [blockers addObject:@"high-risk NetEase settings runtime drift detected; native insertion requires revalidation"];
    } else if(report.runtimeDriftDetected) {
        [evidence addObject:[NSString stringWithFormat:@"runtime drift=%@",driftSeverity]];
    }

    NMRuntimeFingerprint *fingerprint=NMCaptureRuntimeFingerprint();
    NMSettingsContractProfile *profile=NMSettingsContractProfileForCurrentRuntime();
    report.fingerprintComplete=fingerprint.complete;
    report.verifiedProfileMatched=profile.verified &&
        [profile.fingerprint isEqualToString:fingerprint.identifier];
    if(!report.fingerprintComplete)
        [blockers addObject:@"runtime fingerprint is incomplete"];
    if(profile && !report.verifiedProfileMatched)
        [blockers addObject:@"verified contract profile does not match current runtime fingerprint"];
    if(report.verifiedProfileMatched)
        [evidence addObject:[NSString stringWithFormat:@"verified runtime profile=%@",fingerprint.identifier]];

    report.readyForCellConstruction=
        report.knownHost &&
        report.listContainerObserved &&
        report.nativeCellObserved &&
        report.modelObserved &&
        report.initializerABICompatible &&
        report.configurationABICompatible &&
        report.modelConstructionVerified &&
        !report.highRiskRuntimeDrift &&
        report.fingerprintComplete;

    report.readyForNativeInsertion=
        report.readyForCellConstruction &&
        report.sectionContractObserved &&
        report.sectionMutationVerified &&
        (!profile || report.verifiedProfileMatched);

    report.components=@{
        @"probe": [probe dictionaryRepresentation] ?: @{},
        @"cellContract": [cell dictionaryRepresentation] ?: @{},
        @"models": [models dictionaryRepresentation] ?: @{},
        @"section": [section dictionaryRepresentation] ?: @{},
        @"runtimeDrift": drift ?: @{},
        @"runtimeFingerprint": [fingerprint dictionaryRepresentation] ?: @{},
        @"verifiedProfile": profile ? [profile dictionaryRepresentation] : @{}
    };
    report.evidence=evidence;
    report.blockers=blockers;

    if(!host) report.state=NMSettingsReadinessStateUnavailable;
    else if(report.readyForNativeInsertion) report.state=NMSettingsReadinessStateVerified;
    else if(!report.knownHost || !report.listContainerObserved || report.highRiskRuntimeDrift) report.state=NMSettingsReadinessStateBlocked;
    else if(report.nativeCellObserved && report.modelObserved && report.sectionContractObserved)
        report.state=NMSettingsReadinessStateCandidate;
    else report.state=NMSettingsReadinessStateObserving;
    return report;
}

NSString *NMSettingsReadinessStateTitle(NMSettingsReadinessState state) {
    switch(state) {
        case NMSettingsReadinessStateUnavailable:return @"unavailable";
        case NMSettingsReadinessStateObserving:return @"observing";
        case NMSettingsReadinessStateCandidate:return @"candidate";
        case NMSettingsReadinessStateBlocked:return @"blocked";
        case NMSettingsReadinessStateVerified:return @"verified";
    }
    return @"unknown";
}
