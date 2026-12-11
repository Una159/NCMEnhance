#import "NMSettingsContractCandidate.h"
#import "NMRuntimeFingerprint.h"
#import "NMSettingsModelConstructionContract.h"
#import "NMSettingsActionContract.h"
#import "NMSettingsSectionContract.h"
@interface NMSettingsContractCandidate() @property(nonatomic,assign,readwrite)NMContractCandidateState state;@property(nonatomic,copy,readwrite)NSString *fingerprint;@property(nonatomic,copy,readwrite)NSString *modelClass;@property(nonatomic,copy,readwrite)NSString *cellClass;@property(nonatomic,copy,readwrite)NSString *initializerSelector;@property(nonatomic,copy,readwrite)NSString *sectionOwnerClass;@property(nonatomic,copy,readwrite)NSString *sectionMutationSelector;@property(nonatomic,copy,readwrite)NSArray *actionCandidates;@property(nonatomic,copy,readwrite)NSArray *evidence;@property(nonatomic,copy,readwrite)NSArray *blockers;@end
@implementation NMSettingsContractCandidate
- (NSDictionary *)dictionaryRepresentation{return @{@"state":@(self.state),@"fingerprint":self.fingerprint?:@"",@"modelClass":self.modelClass?:@"",@"cellClass":self.cellClass?:@"",@"initializerSelector":self.initializerSelector?:@"",@"sectionOwnerClass":self.sectionOwnerClass?:@"",@"sectionMutationSelector":self.sectionMutationSelector?:@"",@"actionCandidates":self.actionCandidates?:@[],@"evidence":self.evidence?:@[],@"blockers":self.blockers?:@[]};}
@end
NMSettingsContractCandidate *NMBuildSettingsContractCandidate(void){
 NMSettingsContractCandidate *c=[NMSettingsContractCandidate new];NSMutableArray *e=[NSMutableArray array],*b=[NSMutableArray array];c.fingerprint=NMRuntimeFingerprintIdentifier();
 for(NSString *name in @[@"SettingArrowCellModel",@"SettingArrowCellModelStruct"]){if(NSClassFromString(name)){c.modelClass=name;break;}}
 if(!c.modelClass.length)[b addObject:@"arrow model class unavailable"];else{NMSettingsModelConstructionContract *mc=NMResolveSettingsModelConstructionContract(c.modelClass);NSArray *inits=mc.initializers;if(inits.count==1){c.initializerSelector=inits.firstObject[@"name"];[e addObject:@"single initializer candidate observed"];}else if(inits.count>1)[b addObject:@"multiple initializer candidates require device selection"];else[b addObject:@"initializer candidate unavailable"];NMSettingsActionContract *ac=NMResolveSettingsActionContract(c.modelClass);c.actionCandidates=ac.candidates?:@[];if(ac.candidates.count)[e addObject:@"action callback candidates observed"];else[b addObject:@"action callback candidate unavailable"];}
 for(NSString *name in @[@"SettingArrowCell",@"_TtC6BNUser16SettingArrowCell"]){if(NSClassFromString(name)){c.cellClass=name;break;}}if(!c.cellClass.length)[b addObject:@"arrow cell class unavailable"];
 NMSettingsSectionContract *sc=NMResolveSettingsSectionContract();NSMutableArray *mutation=[NSMutableArray array];for(NMSettingsSectionMethod *x in sc.methods)if(x.mutationCandidate)[mutation addObject:x];if(mutation.count==1){NMSettingsSectionMethod *x=mutation.firstObject;c.sectionOwnerClass=x.ownerClass;c.sectionMutationSelector=x.selector;[e addObject:@"single section mutation candidate observed"];}else if(mutation.count>1)[b addObject:@"multiple section mutation candidates require device selection"];else[b addObject:@"section mutation candidate unavailable"];
 c.evidence=e;c.blockers=b;c.state=b.count?NMContractCandidateStateIncomplete:NMContractCandidateStateReviewable;return c;
}
