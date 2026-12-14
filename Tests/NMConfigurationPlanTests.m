#import <Foundation/Foundation.h>
#import "../Sources/Core/NMConfigurationPlan.h"
#include <stdlib.h>
static void Check(BOOL condition,NSString *message) { if (!condition) { NSLog(@"FAIL %@",message); exit(1); } }
int main(void) {
    @autoreleasepool {
        NSDictionary *before=@{@"a":@NO,@"b":@YES,@"omitted":@YES};
        NSDictionary *desired=@{@"a":@YES,@"b":@YES};
        NMConfigurationPlan *plan=NMConfigurationMakePlan(desired,before);
        Check([plan.changedIdentifiers isEqual:@[@"a"]],@"only changed keys");
        Check(plan.desired[@"omitted"]==nil && plan.baseline[@"omitted"]==nil,@"omitted key unaffected");
        Check(NMConfigurationConflicts(plan,before).count==0,@"unchanged baseline");
        Check([NMConfigurationConflicts(plan,@{@"a":@NO,@"b":@NO}) isEqual:@[@"b"]],@"changed setting conflict");
        Check([NMConfigurationConflicts(plan,@{@"a":@NO}) isEqual:@[@"b"]],@"missing setting conflict");
        NSMutableDictionary *mutable=[desired mutableCopy];
        NMConfigurationPlan *snapshot=NMConfigurationMakePlan(mutable,before);
        mutable[@"a"]=@NO;
        Check([snapshot.desired[@"a"] boolValue],@"plan copied");
        Check(NMConfigurationMakePlan(@{},before).changedIdentifiers.count==0,@"empty input");
        NMConfigurationPlan *reverse=NMConfigurationReversePlan(plan);
        Check([reverse.changedIdentifiers isEqual:@[@"a"]],@"reverse includes changed keys only");
        Check(![reverse.desired[@"a"] boolValue] && [reverse.baseline[@"a"] boolValue],@"reverse values");
        Check(NMConfigurationConflicts(reverse,@{@"a":@YES}).count==0,@"reverse unchanged");
        Check([NMConfigurationConflicts(reverse,@{@"a":@NO}) isEqual:@[@"a"]],@"reverse detects subsequent edits");
        Check(NMConfigurationReversePlan(NMConfigurationMakePlan(@{},before)).changedIdentifiers.count==0,@"empty reverse");
        NMConfigurationPlan *missing=NMConfigurationMakePlan(@{@"a":@YES,@"b":@NO},@{@"a":@NO});
        Check([missing.unresolvedIdentifiers isEqual:@[@"b"]],@"missing baseline is unresolved");
        Check([NMConfigurationConflicts(missing,@{@"a":@NO,@"b":@NO}) isEqual:@[@"b"]],@"partial plan cannot be applied");
        Check(NMConfigurationReversePlan(missing).changedIdentifiers.count==0,@"invalid plan not reversible");
        NMConfigurationPlan *malformed=NMConfigurationMakePlan(@{@"a":@YES,@"b":@2},(NSDictionary *)@{@"a":@[@"bad"],@"b":@NO});
        Check([malformed.unresolvedIdentifiers isEqual:@[@"a",@"b"]],@"malformed values are unresolved");
        Check([NMConfigurationConflicts(plan,(NSDictionary *)@{@"a":@NO,@"b":@{}}) isEqual:@[@"b"]],@"malformed value during confirmation conflicts");
        Check(plan.unresolvedIdentifiers.count==0,@"valid plan has no unresolved identifiers");
        NSLog(@"Configuration plan tests passed");
    }
    return 0;
}
