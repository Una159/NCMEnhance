#import "NMNativeMutationPlan.h"
#import "NMSettingsContractRegistry.h"
#import "NMRuntimeFingerprint.h"
#import "NMRuntimeIntrospection.h"
#import "NMSettingsContractValidator.h"
#import "NMSettingsSectionContract.h"
#import <objc/runtime.h>
@interface NMNativeMutationPlan()
@property(nonatomic,assign,readwrite) NMNativeMutationPlanState state;@property(nonatomic,copy,readwrite) NSString *fingerprint;
@property(nonatomic,copy,readwrite) NSString *cellClass;@property(nonatomic,copy,readwrite) NSString *modelClass;
@property(nonatomic,copy,readwrite) NSString *initializerSelector;@property(nonatomic,copy,readwrite) NSString *sectionMutationSelector;
@property(nonatomic,copy,readwrite) NSString *initializerEncoding;@property(nonatomic,copy,readwrite) NSString *mutationEncoding;
@property(nonatomic,assign,readwrite) BOOL initializerObjectSafe;@property(nonatomic,assign,readwrite) BOOL mutationObjectSafe;
@property(nonatomic,copy,readwrite) NSArray *evidence;@property(nonatomic,copy,readwrite) NSArray *blockers;
@end
@implementation NMNativeMutationPlan
- (NSDictionary *)dictionaryRepresentation{return @{@"state":NMNativeMutationPlanStateTitle(self.state),@"fingerprint":self.fingerprint?:@"",@"cellClass":self.cellClass?:@"",@"modelClass":self.modelClass?:@"",@"initializerSelector":self.initializerSelector?:@"",@"sectionMutationSelector":self.sectionMutationSelector?:@"",@"initializerEncoding":self.initializerEncoding?:@"",@"mutationEncoding":self.mutationEncoding?:@"",@"initializerObjectSafe":@(self.initializerObjectSafe),@"mutationObjectSafe":@(self.mutationObjectSafe),@"evidence":self.evidence?:@[],@"blockers":self.blockers?:@[]};}
@end
static BOOL NMEncodingUsesObjectsOnly(const char *types){if(!types)return NO;NSMethodSignature *s=[NSMethodSignature signatureWithObjCTypes:types];if(!s)return NO;for(NSUInteger i=2;i<s.numberOfArguments;i++){const char *t=[s getArgumentTypeAtIndex:i];while(*t=='r'||*t=='n'||*t=='N'||*t=='o'||*t=='O'||*t=='R'||*t=='V')t++;if(*t!='@')return NO;}return YES;}
static Method NMFindMethod(Class cls,NSString *selector){if(!cls||!selector.length)return NULL;SEL sel=NSSelectorFromString(selector);for(Class c=cls;c;c=class_getSuperclass(c)){Method m=class_getInstanceMethod(c,sel);if(m)return m;}return NULL;}
NMNativeMutationPlan *NMBuildNativeMutationPlan(NMSettingsContractProfile *profile){
 NMNativeMutationPlan *p=[NMNativeMutationPlan new];NSMutableArray *e=[NSMutableArray array],*b=[NSMutableArray array];p.fingerprint=NMRuntimeFingerprintIdentifier();
 if(!profile.verified){p.state=NMNativeMutationPlanStateUnavailable;[b addObject:@"verified runtime contract profile unavailable"];p.blockers=b;p.evidence=e;return p;}
 p.cellClass=profile.cellClass;p.modelClass=profile.modelClass;p.initializerSelector=profile.initializerSelector;p.sectionMutationSelector=profile.sectionMutationSelector;
 if(![profile.fingerprint isEqualToString:p.fingerprint])[b addObject:@"profile fingerprint does not match current runtime"];
 Class cell=NSClassFromString(p.cellClass);Method init=NMFindMethod(cell,p.initializerSelector);if(init){p.initializerEncoding=@(method_getTypeEncoding(init));p.initializerObjectSafe=NMEncodingUsesObjectsOnly(method_getTypeEncoding(init));[e addObject:@"initializer resolved from current runtime"];}else[b addObject:@"verified initializer selector no longer resolves"];
 NMSettingsSectionContract *section=NMResolveSettingsSectionContract();NMSettingsSectionMethod *matched=nil;for(NMSettingsSectionMethod *m in section.methods)if([m.selector isEqualToString:p.sectionMutationSelector]){matched=m;break;}
 if(matched){p.mutationEncoding=matched.typeEncoding?:@"";p.mutationObjectSafe=matched.argumentCount>0&&matched.blockers.count==0;[e addObject:@"section mutation selector resolved from current runtime inventory"];}else[b addObject:@"verified section mutation selector no longer resolves"];
 if(!p.initializerObjectSafe)[b addObject:@"initializer ABI is not object-only safe"];
 if(!p.mutationObjectSafe)[b addObject:@"section mutation ABI is not approved for object invocation"];
 p.evidence=e;p.blockers=b;p.state=b.count?NMNativeMutationPlanStateBlocked:NMNativeMutationPlanStateExecutable;return p;
}
NSString *NMNativeMutationPlanStateTitle(NMNativeMutationPlanState s){switch(s){case NMNativeMutationPlanStateUnavailable:return @"unavailable";case NMNativeMutationPlanStateObserved:return @"observed";case NMNativeMutationPlanStateBlocked:return @"blocked";case NMNativeMutationPlanStateExecutable:return @"executable";}return @"unknown";}
