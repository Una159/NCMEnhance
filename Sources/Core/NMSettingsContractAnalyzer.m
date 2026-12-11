#import "NMSettingsContractAnalyzer.h"
#import "NMRuntimeIntrospection.h"

@interface NMSettingsContract ()
@property(nonatomic,copy,readwrite) NSString *role;
@property(nonatomic,copy,readwrite) NSString *resolvedClassName;
@property(nonatomic,assign,readwrite) BOOL available;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *initializers;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *configurationSelectors;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *properties;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *ivars;
@property(nonatomic,assign,readwrite) BOOL safeForNativeInsertion;
@property(nonatomic,assign,readwrite) NMSettingsContractRisk risk;
@property(nonatomic,copy,readwrite) NSString *decisionReason;
@end

@implementation NMSettingsContract
- (NSDictionary *)dictionaryRepresentation {
    return @{
        @"role":self.role?:@"", @"resolvedClassName":self.resolvedClassName?:@"",
        @"available":@(self.available), @"initializers":self.initializers?:@[],
        @"configurationSelectors":self.configurationSelectors?:@[],
        @"properties":self.properties?:@[], @"ivars":self.ivars?:@[],
        @"safeForNativeInsertion":@(self.safeForNativeInsertion),
        @"risk":@(self.risk), @"riskTitle":NMSettingsContractRiskTitle(self.risk),
        @"warnings":NMSettingsContractWarnings(self),
        @"decisionReason":self.decisionReason?:@""
    };
}
@end

static NSArray<NSString *> *NMSelectorsMatching(NMRuntimeClassInfo *info, NSArray<NSString *> *tokens) {
    NSMutableArray *result=[NSMutableArray array];
    for(NMRuntimeMethodInfo *method in info.instanceMethods){
        NSString *lower=method.selectorName.lowercaseString;
        for(NSString *token in tokens) if([lower containsString:token.lowercaseString]){[result addObject:method.selectorName];break;}
    }
    return result;
}

static NMSettingsContract *NMAnalyzeRole(NSString *role, NSArray<NSString *> *candidates) {
    NMSettingsContract *contract=[NMSettingsContract new]; contract.role=role;
    Class resolved=NMRuntimeResolveFirstClass(candidates); contract.available=resolved!=Nil;
    contract.resolvedClassName=resolved?NSStringFromClass(resolved):@"";
    if(!resolved){
        contract.initializers=@[];contract.configurationSelectors=@[];contract.properties=@[];contract.ivars=@[];
        contract.safeForNativeInsertion=NO;contract.risk=NMSettingsContractRiskUnknown;
        contract.decisionReason=@"当前进程未加载候选类";return contract;
    }
    NMRuntimeClassInfo *info=[NMRuntimeClassInfo inspectClassNamed:contract.resolvedClassName];
    contract.initializers=NMSelectorsMatching(info,@[@"init"]);
    contract.configurationSelectors=NMSelectorsMatching(info,@[@"model",@"config",@"title",@"text",@"section",@"cell",@"brick",@"reload",@"update",@"tap",@"action",@"handler"]);
    contract.properties=info.properties;contract.ivars=info.ivars;
    BOOL hasInitializer=contract.initializers.count>0;
    BOOL hasConfiguration=contract.configurationSelectors.count>0;
    if([role isEqualToString:@"controller"]){
        contract.safeForNativeInsertion=NO;contract.risk=NMSettingsContractRiskHigh;
        contract.decisionReason=@"控制器仅用于宿主识别，不直接构造或替换";
    }else if([role isEqualToString:@"arrowCell"]){
        contract.safeForNativeInsertion=hasInitializer&&hasConfiguration;
        contract.risk=contract.safeForNativeInsertion?NMSettingsContractRiskMedium:NMSettingsContractRiskHigh;
        contract.decisionReason=contract.safeForNativeInsertion?@"发现初始化和配置候选入口；启用前仍需确认 Swift 模型参数":@"缺少已确认的初始化或模型配置契约";
    }else if([role isEqualToString:@"frameView"]){
        contract.safeForNativeInsertion=hasInitializer&&hasConfiguration;
        contract.risk=contract.safeForNativeInsertion?NMSettingsContractRiskMedium:NMSettingsContractRiskHigh;
        contract.decisionReason=contract.safeForNativeInsertion?@"发现容器配置候选；仍需确认 section 装配语义":@"尚未确认 section/model 装配契约";
    }else{
        contract.safeForNativeInsertion=NO;contract.risk=NMSettingsContractRiskUnknown;
        contract.decisionReason=@"未知角色默认禁止原生插入";
    }
    return contract;
}

NSArray<NMSettingsContract *> *NMAnalyzeSettingsContracts(void){
    return @[NMAnalyzeRole(@"controller",NMRuntimeClassCandidatesForSettings()),
             NMAnalyzeRole(@"arrowCell",NMRuntimeClassCandidatesForSettingsCell()),
             NMAnalyzeRole(@"frameView",NMRuntimeClassCandidatesForSettingsFrame())];
}
NMSettingsContract *NMSettingsContractForRole(NSString *role){
    for(NMSettingsContract *c in NMAnalyzeSettingsContracts())if([c.role isEqualToString:role])return c;return nil;
}
NSString *NMSettingsContractRiskTitle(NMSettingsContractRisk risk){
    switch(risk){case NMSettingsContractRiskLow:return @"低";case NMSettingsContractRiskMedium:return @"中";case NMSettingsContractRiskHigh:return @"高";case NMSettingsContractRiskUnknown:return @"未知";}return @"未知";
}
NSArray<NSString *> *NMSettingsContractWarnings(NMSettingsContract *contract){
    NSMutableArray *warnings=[NSMutableArray array];
    if(!contract.available)[warnings addObject:@"Runtime class unavailable"];
    if(contract.available&&!contract.initializers.count)[warnings addObject:@"No initializer observed"];
    if(contract.available&&!contract.configurationSelectors.count)[warnings addObject:@"No configuration selector observed"];
    if(contract.risk==NMSettingsContractRiskHigh)[warnings addObject:@"Native insertion must remain disabled"];
    if(contract.safeForNativeInsertion)[warnings addObject:@"Candidate only; device verification is still required"];
    return warnings;
}
NSDictionary *NMSettingsContractSnapshot(void){
    NSMutableArray *items=[NSMutableArray array];NSUInteger available=0,candidates=0,highRisk=0;
    for(NMSettingsContract *c in NMAnalyzeSettingsContracts()){
        [items addObject:[c dictionaryRepresentation]];if(c.available)available++;if(c.safeForNativeInsertion)candidates++;if(c.risk==NMSettingsContractRiskHigh)highRisk++;
    }
    return @{@"contracts":items,@"summary":@{@"available":@(available),@"insertionCandidates":@(candidates),@"highRisk":@(highRisk),@"nativeInsertionEnabled":@NO}};
}
