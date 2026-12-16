#import "NMVisualPolicy.h"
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

static BOOL NMValidSwitchSnapshot(NSDictionary *values) {
    if (![values isKindOfClass:NSDictionary.class] || !values.count) return NO;
    for (id key in values) {
        if (![key isKindOfClass:NSString.class] || ![key length] ||
            !NMPlanBooleanValue(values[key])) return NO;
    }
    return YES;
}

NMConfigurationPlan *NMConfigurationSingleFeaturePlan(NSString *identifier,
                                                        NSDictionary<NSString *,NSNumber *> *current) {
    if (!identifier.length || !NMValidSwitchSnapshot(current) || !current[identifier]) return nil;
    NSMutableDictionary *desired=[NSMutableDictionary dictionaryWithCapacity:current.count];
    for (NSString *key in current) desired[key]=@([key isEqualToString:identifier]);
    return NMConfigurationMakePlan(desired,current);
}

static BOOL NMMatchesSwitchValues(NSDictionary<NSString *,NSNumber *> *values,
                                  NSNumber * (^readValue)(NSString *)) {
    for (NSString *key in values) {
        NSNumber *actual=readValue(key);
        if (!NMPlanBooleanValue(actual) || actual.boolValue!=values[key].boolValue) return NO;
    }
    return YES;
}

NMConfigurationWriteResult NMConfigurationApplyVerified(NMConfigurationPlan *plan,
    NSNumber * (^readValue)(NSString *), void (^writeValue)(NSString *, BOOL)) {
    if (!plan || !readValue || !writeValue || plan.unresolvedIdentifiers.count ||
        !NMMatchesSwitchValues(plan.baseline,readValue)) return NMConfigurationWriteConflict;

    NSMutableArray<NSString *> *attempted=[NSMutableArray array];
    BOOL failed=NO;
    for (NSNumber *phase in @[@NO,@YES]) {
        for (NSString *key in plan.changedIdentifiers) {
            if (plan.desired[key].boolValue!=phase.boolValue) continue;
            if (![plan.baseline[key] isEqual:readValue(key)]) {
                failed=YES;
                break;
            }
            [attempted addObject:key];
            writeValue(key,phase.boolValue);
            if (![plan.desired[key] isEqual:readValue(key)]) {
                failed=YES;
                break;
            }
        }
        if (failed) break;
    }
    if (!failed && NMMatchesSwitchValues(plan.desired,readValue)) return NMConfigurationWriteSuccess;

    // Only revert writes we attempted, in reverse order. Never overwrite an
    // unrelated switch changed by another observer while applying the plan.
    for (NSString *key in attempted.reverseObjectEnumerator) {
        if ([plan.desired[key] isEqual:readValue(key)]) writeValue(key,plan.baseline[key].boolValue);
    }
    return NMMatchesSwitchValues(plan.baseline,readValue)
        ? NMConfigurationWriteRolledBack : NMConfigurationWriteIncomplete;
}

static NSString *const NMTestBackupKey=@"NCMEnhance.Settings.SingleFeatureBackup.v1";

@interface NMTestConfigurationBackup ()
@property(nonatomic,strong) NSUserDefaults *defaults;
@property(nonatomic,strong) id record;
@end

@implementation NMTestConfigurationBackup
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults {
    self=[super init];
    if (self) {
        _defaults=defaults;
        _record=[defaults objectForKey:NMTestBackupKey];
    }
    return self;
}

- (BOOL)exists { return self.record!=nil; }

- (BOOL)isCurrent {
    id live=[self.defaults objectForKey:NMTestBackupKey];
    return self.record ? [self.record isEqual:live] : live==nil;
}

- (NMConfigurationPlan *)restorePlanForValues:(NSDictionary<NSString *,NSNumber *> *)current {
    if (![self.record isKindOfClass:NSDictionary.class] || !NMValidSwitchSnapshot(current)) return nil;
    NSDictionary *record=self.record;
    NSString *session=record[@"session"];
    NSDictionary *original=record[@"original"];
    if (![session isKindOfClass:NSString.class] || !session.length ||
        !NMValidSwitchSnapshot(original)) return nil;
    // A newer plugin may add keys. Never infer their previous state.
    NSDictionary *expanded=NMExpandedVisualSettings(original,[NSSet setWithArray:current.allKeys]);
    NMConfigurationPlan *plan=NMConfigurationMakePlan(expanded,current);
    return plan.unresolvedIdentifiers.count ? nil : plan;
}

- (BOOL)preserveOriginalValues:(NSDictionary<NSString *,NSNumber *> *)current {
    if (![self isCurrent] || !NMValidSwitchSnapshot(current)) return NO;
    if (self.exists) {
        // Do not silently extend the session to unprotected new switches.
        NMConfigurationPlan *restore=[self restorePlanForValues:current];
        return restore && restore.desired.count==current.count;
    }
    NSDictionary *record=@{@"session":NSUUID.UUID.UUIDString,@"original":[current copy]};
    [self.defaults setObject:record forKey:NMTestBackupKey];
    if (![record isEqual:[self.defaults objectForKey:NMTestBackupKey]]) return NO;
    self.record=record;
    return YES;
}

- (BOOL)removeIfCurrent {
    if (!self.exists || ![self isCurrent]) return NO;
    [self.defaults removeObjectForKey:NMTestBackupKey];
    if ([self.defaults objectForKey:NMTestBackupKey]) return NO;
    self.record=nil;
    return YES;
}
@end
