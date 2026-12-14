#import "NMConfigurationPlan.h"

@interface NMConfigurationPlan ()
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSNumber *> *baseline;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSNumber *> *desired;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *changedIdentifiers;
@end
@implementation NMConfigurationPlan
@end

NMConfigurationPlan *NMConfigurationMakePlan(NSDictionary<NSString *,NSNumber *> *desired,
                                              NSDictionary<NSString *,NSNumber *> *current) {
    NSMutableDictionary *baseline=[NSMutableDictionary dictionary];
    NSMutableDictionary *target=[NSMutableDictionary dictionary];
    NSMutableArray *changed=[NSMutableArray array];
    for (NSString *key in desired) {
        NSNumber *before=current[key];
        NSNumber *after=desired[key];
        if (!before || !after) continue;
        baseline[key]=@([before boolValue]);
        target[key]=@([after boolValue]);
        if ([before boolValue]!=[after boolValue]) [changed addObject:key];
    }
    [changed sortUsingSelector:@selector(compare:)];
    NMConfigurationPlan *plan=[NMConfigurationPlan new];
    plan.baseline=baseline;
    plan.desired=target;
    plan.changedIdentifiers=changed;
    return plan;
}

NSArray<NSString *> *NMConfigurationConflicts(NMConfigurationPlan *plan,NSDictionary<NSString *,NSNumber *> *current) {
    NSMutableArray *conflicts=[NSMutableArray array];
    for (NSString *key in plan.baseline) {
        NSNumber *value=current[key];
        if (!value || [value boolValue]!=[plan.baseline[key] boolValue]) [conflicts addObject:key];
    }
    [conflicts sortUsingSelector:@selector(compare:)];
    return [conflicts copy];
}

NMConfigurationPlan *NMConfigurationReversePlan(NMConfigurationPlan *plan) {
    NSMutableDictionary *desired=[NSMutableDictionary dictionary];
    NSMutableDictionary *current=[NSMutableDictionary dictionary];
    for (NSString *key in plan.changedIdentifiers) {
        desired[key]=plan.baseline[key];
        current[key]=plan.desired[key];
    }
    return NMConfigurationMakePlan(desired,current);
}
