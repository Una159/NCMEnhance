#import "NMSettingsSectionContract.h"
#import "NMRuntimeIntrospection.h"
#import <objc/runtime.h>

@interface NMSettingsSectionMethod ()
@property(nonatomic,copy,readwrite) NSString *ownerClass;
@property(nonatomic,copy,readwrite) NSString *selector;
@property(nonatomic,copy,readwrite) NSString *typeEncoding;
@property(nonatomic,copy,readwrite) NSString *semanticRole;
@property(nonatomic,assign,readwrite) NSUInteger argumentCount;
@property(nonatomic,assign,readwrite) BOOL readOnlyCandidate;
@property(nonatomic,assign,readwrite) BOOL mutationCandidate;
@property(nonatomic,assign,readwrite) BOOL safeToObserve;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *blockers;
@end
@implementation NMSettingsSectionMethod
- (NSDictionary *)dictionaryRepresentation {
    return @{@"ownerClass":self.ownerClass?:@"",@"selector":self.selector?:@"",
             @"typeEncoding":self.typeEncoding?:@"",@"semanticRole":self.semanticRole?:@"unknown",
             @"argumentCount":@(self.argumentCount),@"readOnlyCandidate":@(self.readOnlyCandidate),
             @"mutationCandidate":@(self.mutationCandidate),@"safeToObserve":@(self.safeToObserve),
             @"blockers":self.blockers?:@[]};
}
@end

@interface NMSettingsSectionContract ()
@property(nonatomic,assign,readwrite) NMSettingsSectionContractState state;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *runtimeClasses;
@property(nonatomic,copy,readwrite) NSArray<NMSettingsSectionMethod *> *methods;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *readSelectors;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *mutationSelectors;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *blockers;
@property(nonatomic,assign,readwrite) BOOL mayObserve;
@property(nonatomic,assign,readwrite) BOOL mayMutate;
@end
@implementation NMSettingsSectionContract
- (NSDictionary *)dictionaryRepresentation {
    NSMutableArray *items=[NSMutableArray array];
    for(NMSettingsSectionMethod *method in self.methods) [items addObject:[method dictionaryRepresentation]];
    return @{@"state":NMSettingsSectionContractStateTitle(self.state),
             @"runtimeClasses":self.runtimeClasses?:@[],@"methods":items,
             @"readSelectors":self.readSelectors?:@[],@"mutationSelectors":self.mutationSelectors?:@[],
             @"blockers":self.blockers?:@[],@"mayObserve":@(self.mayObserve),@"mayMutate":@(self.mayMutate)};
}
@end

static BOOL NMContainsAny(NSString *value, NSArray<NSString *> *tokens) {
    NSString *lower=value.lowercaseString;
    for(NSString *token in tokens) if([lower containsString:token]) return YES;
    return NO;
}
static NSString *NMSectionSemanticRole(NSString *selector) {
    if(NMContainsAny(selector,@[@"numberofsections",@"sectioncount"])) return @"section-count";
    if(NMContainsAny(selector,@[@"numberofitems",@"numberofrows",@"itemcount",@"rowcount"])) return @"item-count";
    if(NMContainsAny(selector,@[@"model",@"models",@"datasource",@"dataSource"])) return @"model-data";
    if(NMContainsAny(selector,@[@"brick",@"bricks"])) return @"brick-data";
    if(NMContainsAny(selector,@[@"reload"])) return @"reload";
    if(NMContainsAny(selector,@[@"insert",@"append",@"add"])) return @"insert";
    if(NMContainsAny(selector,@[@"delete",@"remove"])) return @"remove";
    if(NMContainsAny(selector,@[@"update",@"replace",@"set"])) return @"update";
    if(NMContainsAny(selector,@[@"section"])) return @"section";
    if(NMContainsAny(selector,@[@"cell",@"item",@"row"])) return @"item";
    return @"unknown";
}
static BOOL NMReadRole(NSString *role) {
    return [@[@"section-count",@"item-count",@"model-data",@"brick-data",@"section",@"item"] containsObject:role];
}
static BOOL NMMutationRole(NSString *role) {
    return [@[@"reload",@"insert",@"remove",@"update"] containsObject:role];
}
static NMSettingsSectionMethod *NMBuildMethod(NMRuntimeClassInfo *info,NMRuntimeMethodInfo *methodInfo) {
    NMSettingsSectionMethod *item=[NMSettingsSectionMethod new];
    item.ownerClass=info.resolvedName?:info.requestedName?:@"";
    item.selector=methodInfo.selectorName?:@"";
    item.typeEncoding=methodInfo.typeEncoding?:@"";
    item.semanticRole=NMSectionSemanticRole(item.selector);
    Class cls=NSClassFromString(item.ownerClass);
    Method method=cls?class_getInstanceMethod(cls,NSSelectorFromString(item.selector)):NULL;
    item.argumentCount=method?MAX((NSInteger)method_getNumberOfArguments(method)-2,0):0;
    item.readOnlyCandidate=NMReadRole(item.semanticRole);
    item.mutationCandidate=NMMutationRole(item.semanticRole);
    item.safeToObserve=method!=NULL;
    NSMutableArray *blockers=[NSMutableArray array];
    if(!method)[blockers addObject:@"selector unavailable on runtime class"];
    if(item.mutationCandidate)[blockers addObject:@"mutation selector requires exact model/section ownership verification"];
    if([item.ownerClass hasPrefix:@"_Tt"]||[item.ownerClass containsString:@"."])
        [blockers addObject:@"Swift runtime owner requires ABI and lifetime verification"];
    item.blockers=blockers;
    return item;
}
static NSArray<NSString *> *NMSectionOwnerCandidates(void) {
    NSMutableOrderedSet *names=[NSMutableOrderedSet orderedSet];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettings()];
    [names addObjectsFromArray:NMRuntimeClassCandidatesForSettingsFrame()];
    [names addObjectsFromArray:@[@"BNSettingFrameView",@"SettingFrameView",@"SettingViewController"]];
    return names.array;
}

NMSettingsSectionContract *NMResolveSettingsSectionContract(void) {
    NMSettingsSectionContract *contract=[NMSettingsSectionContract new];
    NSMutableArray *classes=[NSMutableArray array],*methods=[NSMutableArray array];
    NSMutableOrderedSet *reads=[NSMutableOrderedSet orderedSet],*mutations=[NSMutableOrderedSet orderedSet];
    for(NSString *candidate in NMSectionOwnerCandidates()) {
        Class cls=NSClassFromString(candidate);
        if(!cls) continue;
        NSString *resolved=NSStringFromClass(cls);
        if([classes containsObject:resolved]) continue;
        [classes addObject:resolved];
        NMRuntimeClassInfo *info=[NMRuntimeClassInfo inspectClassNamed:resolved];
        for(NMRuntimeMethodInfo *methodInfo in info.instanceMethods) {
            NSString *role=NMSectionSemanticRole(methodInfo.selectorName);
            if([role isEqualToString:@"unknown"]) continue;
            NMSettingsSectionMethod *item=NMBuildMethod(info,methodInfo);
            [methods addObject:item];
            if(item.readOnlyCandidate)[reads addObject:item.selector];
            if(item.mutationCandidate)[mutations addObject:item.selector];
            if(methods.count>=160) break;
        }
    }
    contract.runtimeClasses=classes;
    contract.methods=methods;
    contract.readSelectors=reads.array;
    contract.mutationSelectors=mutations.array;
    contract.mayObserve=classes.count>0 && (reads.count>0||methods.count>0);
    contract.mayMutate=NO;
    NSMutableArray *blockers=[NSMutableArray array];
    if(!classes.count)[blockers addObject:@"no NetEase settings controller/frame runtime class resolved"];
    if(!reads.count)[blockers addObject:@"no section/model read selector observed"];
    if(!mutations.count)[blockers addObject:@"no section mutation selector observed"];
    [blockers addObject:@"native section mutation remains disabled until exact device contract is verified"];
    contract.blockers=blockers;
    if(!classes.count) contract.state=NMSettingsSectionContractStateUnavailable;
    else if(!methods.count) contract.state=NMSettingsSectionContractStateBlocked;
    else if(mutations.count) contract.state=NMSettingsSectionContractStateCandidate;
    else contract.state=NMSettingsSectionContractStateObserved;
    return contract;
}
NSDictionary *NMSettingsSectionContractSnapshot(void){return [[NMResolveSettingsSectionContract() dictionaryRepresentation] copy];}
NSString *NMSettingsSectionContractStateTitle(NMSettingsSectionContractState state){
    switch(state){case NMSettingsSectionContractStateUnavailable:return @"unavailable";case NMSettingsSectionContractStateObserved:return @"observed";case NMSettingsSectionContractStateCandidate:return @"candidate";case NMSettingsSectionContractStateBlocked:return @"blocked";}return @"unknown";
}
