#import "NMNativeInvocationAdapter.h"
#import "NMNativeMutationPlan.h"
#import "NMNativeOwnershipContract.h"
#import "NMSettingsSectionContract.h"
@implementation NMNativeInvocationAdapter
+ (NSDictionary *)prepareInvocationForPlan:(NMNativeMutationPlan *)plan host:(id)host{
 if(!plan||!host)return @{@"ready":@NO,@"reason":@"missing plan or host"};
 NMSettingsSectionContract *section=NMResolveSettingsSectionContract();NMSettingsSectionMethod *method=nil;for(NMSettingsSectionMethod *m in section.methods)if([m.selector isEqualToString:plan.sectionMutationSelector]){method=m;break;}
 NMNativeOwnershipContract *ownership=method?NMResolveNativeOwnershipContract(method.ownerClass,method.selector,method.argumentCount):nil;
 BOOL ownerMatches=method&&[host isKindOfClass:NSClassFromString(method.ownerClass)];
 BOOL ready=plan.state==NMNativeMutationPlanStateExecutable&&ownership.safeForInvocation&&ownerMatches;
 return @{@"ready":@(ready),@"ownerMatchesHost":@(ownerMatches),@"plan":[plan dictionaryRepresentation],@"ownership":ownership?[ownership dictionaryRepresentation]:@{},@"reason":ready?@"invocation envelope validated":(ownerMatches?@"ownership contract not executable":@"mutation owner is not the visible settings host")};
}
+ (BOOL)canExecutePlan:(NMNativeMutationPlan *)plan host:(id)host reason:(NSString **)reason{NSDictionary *d=[self prepareInvocationForPlan:plan host:host];if(reason)*reason=d[@"reason"];return [d[@"ready"] boolValue];}
@end
