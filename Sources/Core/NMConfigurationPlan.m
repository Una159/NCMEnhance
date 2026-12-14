#import "NMConfigurationPlan.h"

@interface NMConfigurationPlan ()
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSNumber *> *baseline;
@property(nonatomic,copy,readwrite) NSDictionary<NSString *,NSNumber *> *desired;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *changedIdentifiers;
@property(nonatomic,copy,readwrite) NSArray<NSString *> *unresolvedIdentifiers;
@end
@implementation NMConfigurationPlan
@end

static BOOL NMPlanBooleanValue(id value) {
    return [value isKindOfClass:NSNumber.class] &&
           ([value isEqualToNumber:@0] || [value isEqualToNumber:@1]);
}

NMConfigurationPlan *NMConfigurationMakePlan(NSDictionary<NSString *,NSNumber *> *desired,
                                              NSDictionary<NSString *,NSNumber *> *current) {
    NSMutableDictionary *baseline=[NSMutableDictionary dictionary];
    NSMutableDictionary *target=[NSMutableDictionary dictionary];
    NSMutableArray *changed=[NSMutableArray array];
    NSMutableArray *unresolved=[NSMutableArray array];
    for (NSString *key in desired) {
        NSNumber *before=current[key];
        NSNumber *after=desired[key];
        if (!NMPlanBooleanValue(before) || !NMPlanBooleanValue(after)) {
            [unresolved addObject:key];
            continue;
        }
        baseline[key]=@([before boolValue]);
        target[key]=@([after boolValue]);
        if ([before boolValue]!=[after boolValue]) [changed addObject:key];
    }
    [changed sortUsingSelector:@selector(compare:)];
    [unresolved sortUsingSelector:@selector(compare:)];
    NMConfigurationPlan *plan=[NMConfigurationPlan new];
    plan.baseline=baseline;
    plan.desired=target;
    plan.changedIdentifiers=changed;
    plan.unresolvedIdentifiers=unresolved;
    return plan;
}

NSArray<NSString *> *NMConfigurationConflicts(NMConfigurationPlan *plan,NSDictionary<NSString *,NSNumber *> *current) {
    NSMutableArray *conflicts=[NSMutableArray arrayWithArray:plan.unresolvedIdentifiers ?: @[]];
    for (NSString *key in plan.baseline) {
        NSNumber *value=current[key];
        if (!NMPlanBooleanValue(value) || [value boolValue]!=[plan.baseline[key] boolValue]) [conflicts addObject:key];
    }
    [conflicts sortUsingSelector:@selector(compare:)];
    return [conflicts copy];
}

NMConfigurationPlan *NMConfigurationReversePlan(NMConfigurationPlan *plan) {
    NSMutableDictionary *desired=[NSMutableDictionary dictionary];
    NSMutableDictionary *current=[NSMutableDictionary dictionary];
    if (plan.unresolvedIdentifiers.count) return NMConfigurationMakePlan(@{},@{});
    for (NSString *key in plan.changedIdentifiers) {
        desired[key]=plan.baseline[key];
        current[key]=plan.desired[key];
    }
    return NMConfigurationMakePlan(desired,current);
}
