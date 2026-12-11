#import "NMNativeSettingsMutationExecutor.h"
#import "NMNativeSettingsBridgeEvidence.h"
#import "../Core/NMSettingsContractRegistry.h"
#import "../Core/NMRuntimeFingerprint.h"
#import "../Core/NMEventStore.h"
#import "../Core/NMNativeMutationPlan.h"
#import "../Core/NMNativeInvocationGuard.h"
#import "../Core/NMNativeInvocationAdapter.h"
#import "../Core/NMSettingsModelConstructionContract.h"
#import "../Core/NMSettingsSectionObjectShape.h"
#import "../Core/NMSettingsSectionContract.h"
@interface NMNativeSettingsMutationExecutor() @property(nonatomic,copy) NSDictionary *lastAttempt; @end
@implementation NMNativeSettingsMutationExecutor
+ (instancetype)sharedExecutor{static id x;static dispatch_once_t once;dispatch_once(&once,^{x=[self new];});return x;}
- (BOOL)executeForHost:(UIViewController *)host transaction:(NMNativeSettingsTransaction *)tx error:(NSError **)error{
 NMSettingsContractProfile *profile=NMSettingsContractProfileForCurrentRuntime();
 NSMutableDictionary *attempt=[NSMutableDictionary dictionary];attempt[@"fingerprint"]=NMRuntimeFingerprintIdentifier()?:@"";attempt[@"profile"]=profile?[profile dictionaryRepresentation]:@{};
 if(!profile.verified){attempt[@"result"]=@"rejected";attempt[@"reason"]=@"no verified runtime-scoped contract profile";self.lastAttempt=attempt;return NO;}
 if(![profile.fingerprint isEqualToString:NMRuntimeFingerprintIdentifier()]){attempt[@"result"]=@"rejected";attempt[@"reason"]=@"contract fingerprint mismatch";self.lastAttempt=attempt;return NO;}
 NMNativeMutationPlan *plan=NMBuildNativeMutationPlan(profile);
 attempt[@"plan"]=[plan dictionaryRepresentation];
 NSDictionary *initGuard=[NMNativeInvocationGuard validateClass:profile.cellClass selector:profile.initializerSelector expectedObjectArguments:NSMakeRange(0,3) requireObjectReturn:YES];
 attempt[@"initializerGuard"]=initGuard;
 if(plan.state!=NMNativeMutationPlanStateExecutable || ![initGuard[@"safe"] boolValue]){attempt[@"result"]=@"rejected";attempt[@"reason"]=@"mutation plan failed ABI/runtime validation";self.lastAttempt=attempt;NMRecordSettingsBridgeEvidence(@"mutation.plan",NSStringFromClass(host.class),profile.sectionMutationSelector,@"",attempt);return NO;}
 NSString *adapterReason=nil;BOOL adapterReady=[NMNativeInvocationAdapter canExecutePlan:plan host:host reason:&adapterReason];
 attempt[@"invocationAdapter"]=[NMNativeInvocationAdapter prepareInvocationForPlan:plan host:host];
 attempt[@"modelConstruction"]=[NMResolveSettingsModelConstructionContract(profile.modelClass) dictionaryRepresentation];
 NMSettingsSectionContract *sectionContract=NMResolveSettingsSectionContract();
 for(NMSettingsSectionMethod *method in sectionContract.methods) {
   if([method.selector isEqualToString:profile.sectionMutationSelector]) {
     attempt[@"sectionObjectShape"]=[NMResolveSettingsSectionObjectShape(method.ownerClass,method.selector) dictionaryRepresentation];
     break;
   }
 }
 if(!adapterReady){attempt[@"result"]=@"gated";attempt[@"reason"]=adapterReason?:@"invocation ownership contract not ready";self.lastAttempt=attempt;NMRecordSettingsBridgeEvidence(@"mutation.ownership",NSStringFromClass(host.class),profile.sectionMutationSelector,@"",attempt);return NO;}
 // The transaction layer is now executable, but the actual selector invocation
 // remains fail-closed until device evidence identifies the exact model object
 // constructor and section mutation argument ownership.
 attempt[@"result"]=@"gated";attempt[@"reason"]=@"verified profile exists; exact mutation argument ownership still required";self.lastAttempt=attempt;
 NMRecordSettingsBridgeEvidence(@"mutation.gate",NSStringFromClass(host.class),profile.sectionMutationSelector,@"",attempt);
 NMEventRecord(NMEventLevelInfo,@"settings.mutation",@"mutation executor retained fail-closed",attempt);
 return NO;
}
- (NSDictionary *)diagnosticSnapshot{return self.lastAttempt?:@{@"result":@"never-attempted"};}
@end
