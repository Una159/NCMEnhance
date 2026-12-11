#import "NMNativeSettingsBridge.h"
#import "NMNativeSettingsProbe.h"
#import "NMNativeSettingsBridgeEvidence.h"
#import "../Core/NMSettingsContractAnalyzer.h"
#import "../Core/NMRuntimeIntrospection.h"
#import "../Core/NMEventStore.h"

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
 return @{@"state":NMNativeSettingsBridgeStateTitle(self.state),@"mayConstructNativeCell":@(self.mayConstructNativeCell),@"mayMutateNativeSections":@(self.mayMutateNativeSections),@"shouldUseFallback":@(self.shouldUseFallback),@"reason":self.reason?:@"",@"evidence":self.evidence?:@[],@"blockers":self.blockers?:@[]};
}
@end

@interface NMNativeSettingsBridge ()
@property(nonatomic,copy) NSString *verifiedInitializer;
@property(nonatomic,copy) NSString *verifiedCellClass;
@property(nonatomic,copy) NSString *verifiedModelClass;
@property(nonatomic,copy) NSString *verifiedSectionMutationSelector;
@property(nonatomic,strong) NSDictionary *lastDecision;
@end

@implementation NMNativeSettingsBridge
+ (instancetype)sharedBridge { static id bridge; static dispatch_once_t once; dispatch_once(&once,^{bridge=[self new];}); return bridge; }

- (void)recordContract:(NMSettingsContract *)contract category:(NSString *)category {
 if(!contract.available)return;
 NMRecordSettingsBridgeEvidence(category,contract.resolvedClassName,@"",@"",@{@"risk":NMSettingsContractRiskTitle(contract.risk),@"safeCandidate":@(contract.safeForNativeInsertion),@"initializers":contract.initializers?:@[],@"configurationSelectors":contract.configurationSelectors?:@[]});
 for(NSString *selector in contract.initializers) NMRecordSettingsBridgeEvidence([category stringByAppendingString:@".initializer"],contract.resolvedClassName,selector,@"",@{});
 for(NSString *selector in contract.configurationSelectors) NMRecordSettingsBridgeEvidence([category stringByAppendingString:@".configuration"],contract.resolvedClassName,selector,@"",@{});
}

- (NMNativeSettingsBridgeDecision *)evaluateHost:(UIViewController *)host {
 NMNativeSettingsBridgeDecision *decision=[NMNativeSettingsBridgeDecision new];
 NSMutableArray *evidence=[NSMutableArray array],*blockers=[NSMutableArray array];
 if(!host){decision.state=NMNativeSettingsBridgeStateUnavailable;decision.shouldUseFallback=YES;decision.reason=@"settings host is nil";decision.evidence=@[];decision.blockers=@[@"missing host"];return decision;}
 NSString *hostName=NSStringFromClass(host.class);
 [evidence addObject:[NSString stringWithFormat:@"host=%@",hostName]];
 NMRecordSettingsBridgeEvidence(@"host",hostName,@"",@"",@{@"visible":@(host.viewIfLoaded.window!=nil)});
 BOOL knownHost=NO;
 for(NSString *candidate in NMRuntimeClassCandidatesForSettings()){Class cls=NSClassFromString(candidate);if(cls&&[host isKindOfClass:cls]){knownHost=YES;break;}}
 if(!knownHost)[blockers addObject:@"host is not a verified NetEase settings controller"];

 NMNativeSettingsProbeResult *probe=NMProbeNativeSettingsHost(host);
 [evidence addObject:[NSString stringWithFormat:@"views=%lu",(unsigned long)probe.viewCount]];
 [evidence addObject:probe.hasCollectionView?@"collectionView=yes":@"collectionView=no"];
 [evidence addObject:probe.hasTableView?@"tableView=yes":@"tableView=no"];
 NMRecordSettingsBridgeEvidence(@"host.probe",hostName,@"",@"",@{@"views":@(probe.viewCount),@"table":@(probe.hasTableView),@"collection":@(probe.hasCollectionView),@"visibleCellClasses":probe.visibleCellClasses?:@[]});
 if(!probe.hasCollectionView&&!probe.hasTableView)[blockers addObject:@"no supported settings list container observed"];

 NMSettingsContract *cell=NMSettingsContractForRole(@"arrowCell");
 NMSettingsContract *frame=NMSettingsContractForRole(@"frameView");
 [self recordContract:cell category:@"contract.cell"];
 [self recordContract:frame category:@"contract.frame"];
 if(cell.available)[evidence addObject:[NSString stringWithFormat:@"cell=%@",cell.resolvedClassName]];else [blockers addObject:@"SettingArrowCell runtime class unavailable"];
 if(frame.available)[evidence addObject:[NSString stringWithFormat:@"frame=%@",frame.resolvedClassName]];else [blockers addObject:@"SettingFrameView runtime class unavailable"];

 BOOL initializerVerified=self.verifiedInitializer.length&&self.verifiedCellClass.length&&self.verifiedModelClass.length;
 BOOL sectionVerified=self.verifiedSectionMutationSelector.length;
 if(initializerVerified)[evidence addObject:[NSString stringWithFormat:@"verified initializer=%@",self.verifiedInitializer]];else [blockers addObject:@"native cell initializer/model contract not verified"];
 if(sectionVerified)[evidence addObject:[NSString stringWithFormat:@"verified section mutation=%@",self.verifiedSectionMutationSelector]];else [blockers addObject:@"native section mutation contract not verified"];
 decision.mayConstructNativeCell=knownHost&&cell.available&&initializerVerified;
 decision.mayMutateNativeSections=decision.mayConstructNativeCell&&frame.available&&sectionVerified;
 decision.shouldUseFallback=!decision.mayMutateNativeSections;
 if(!knownHost||!cell.available||!frame.available){decision.state=NMNativeSettingsBridgeStateBlocked;decision.reason=@"required NetEase runtime components are unavailable";}
 else if(decision.mayMutateNativeSections){decision.state=NMNativeSettingsBridgeStateVerified;decision.reason=@"all native insertion contracts were explicitly verified";}
 else if(cell.safeForNativeInsertion||frame.safeForNativeInsertion){decision.state=NMNativeSettingsBridgeStateCandidate;decision.reason=@"runtime candidates exist but invocation contracts remain unverified";}
 else {decision.state=NMNativeSettingsBridgeStateObserving;decision.reason=@"collecting runtime evidence; native mutation remains disabled";}
 decision.evidence=evidence;decision.blockers=blockers;self.lastDecision=[decision dictionaryRepresentation];
 NMRecordSettingsBridgeEvidence(@"gate",hostName,@"",@"",[decision dictionaryRepresentation]);
 NMEventRecord(decision.state==NMNativeSettingsBridgeStateBlocked?NMEventLevelWarning:NMEventLevelInfo,@"settings.bridge",@"native settings bridge evaluated",[decision dictionaryRepresentation]);
 return decision;
}
- (BOOL)attachToHostIfVerified:(UIViewController *)host {
 NMNativeSettingsBridgeDecision *decision=[self evaluateHost:host];
 if(!decision.mayMutateNativeSections){NMEventRecord(NMEventLevelInfo,@"settings.bridge",@"native insertion skipped; fallback retained",[decision dictionaryRepresentation]);return NO;}
 NMEventRecord(NMEventLevelWarning,@"settings.bridge",@"contracts verified but mutation implementation remains gated",nil);return NO;
}
- (void)recordVerifiedInitializer:(NSString *)selector cellClass:(NSString *)cellClass modelClass:(NSString *)modelClass {
 if(!selector.length||!cellClass.length||!modelClass.length)return;self.verifiedInitializer=[selector copy];self.verifiedCellClass=[cellClass copy];self.verifiedModelClass=[modelClass copy];
 NMRecordSettingsBridgeEvidence(@"verified.initializer",cellClass,selector,@"",@{@"modelClass":modelClass});
}
- (void)recordVerifiedSectionMutationSelector:(NSString *)selector {
 if(!selector.length)return;self.verifiedSectionMutationSelector=[selector copy];NMRecordSettingsBridgeEvidence(@"verified.section",@"",selector,@"",@{});
}
- (NSDictionary *)diagnosticSnapshot {return @{@"verifiedInitializer":self.verifiedInitializer?:@"",@"verifiedCellClass":self.verifiedCellClass?:@"",@"verifiedModelClass":self.verifiedModelClass?:@"",@"verifiedSectionMutationSelector":self.verifiedSectionMutationSelector?:@"",@"lastDecision":self.lastDecision?:@{},@"mutationImplementationEnabled":@NO};}
@end
NSString *NMNativeSettingsBridgeStateTitle(NMNativeSettingsBridgeState state){switch(state){case NMNativeSettingsBridgeStateUnavailable:return @"Unavailable";case NMNativeSettingsBridgeStateObserving:return @"Observing";case NMNativeSettingsBridgeStateCandidate:return @"Candidate";case NMNativeSettingsBridgeStateVerified:return @"Verified";case NMNativeSettingsBridgeStateBlocked:return @"Blocked";}return @"Unknown";}
