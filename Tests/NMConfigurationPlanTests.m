#import <Foundation/Foundation.h>
#import "../Sources/Core/NMConfigurationPlan.h"
#include <stdlib.h>
#import "../Sources/Core/NMVisualPolicy.h"
static void Check(BOOL condition,NSString *message) { if (!condition) { NSLog(@"FAIL %@",message); exit(1); } }

// Exercise all 2^13 starting masks against all 13 possible targets.
// Use an identifier that sorts first as well as one that sorts last so the
// test fails if the implementation just writes in alphabetical order.
static void CheckExclusiveSwitching(void) {
    const NSUInteger count=13;
    NSMutableArray<NSString *> *keys=[NSMutableArray array];
    for (NSUInteger i=0;i<count;i++) {
        [keys addObject:[NSString stringWithFormat:@"switch.%02lu",(unsigned long)i]];
    }
    for (NSUInteger mask=0;mask<((NSUInteger)1<<count);mask++) {
        @autoreleasepool {
            NSMutableDictionary *initial=[NSMutableDictionary dictionary];
            for (NSUInteger i=0;i<count;i++) initial[keys[i]]=@((BOOL)((mask>>i)&1));
            for (NSString *target in keys) {
                NSMutableDictionary *live=[initial mutableCopy];
                NMConfigurationPlan *plan=NMConfigurationSingleFeaturePlan(target,live);
                Check(plan && plan.desired.count==count,@"single-feature plan covers all registered switches");
                __block NSUInteger writes=0;
                NMConfigurationWriteResult result=NMConfigurationApplyVerified(plan,
                    ^NSNumber *(NSString *key) { return live[key]; },
                    ^(NSString *key, BOOL value) {
                        if (value) {
                            Check([target isEqualToString:key],@"only selected switch may be enabled");
                            for (NSNumber *v in live.allValues) Check(!v.boolValue,@"disable before enabling");
                        }
                        live[key]=@(value);
                        writes++;
                    });
                Check(result==NMConfigurationWriteSuccess,@"switch transition completed");
                Check(writes==plan.changedIdentifiers.count,@"only changed switches written");
                for (NSString *key in keys) {
                    Check([live[key] boolValue]==[key isEqualToString:target],@"one target remains");
                }
                Check([plan.baseline isEqual:initial],@"baseline remains immutable");
            }
        }
    }
    Check(!NMConfigurationSingleFeaturePlan(@"missing",@{@"one":@YES}),@"target must exist");
    Check(!NMConfigurationSingleFeaturePlan(@"one",@{}),@"empty registry");
    Check(!NMConfigurationSingleFeaturePlan(@"one",@{@"one":@2}),@"malformed preference");
    Check(!NMConfigurationSingleFeaturePlan(@"one",@{@"one":@NO,@"":@YES}),@"empty key");
}

static void CheckFailedWrites(void) {
    NSDictionary *initial=@{@"a":@NO,@"z":@YES,@"other":@NO};
    NMConfigurationPlan *plan=NMConfigurationSingleFeaturePlan(@"a",initial);
    NSMutableDictionary *live=[initial mutableCopy];
    NSNumber *(^read)(NSString *)=^NSNumber *(NSString *key) { return live[key]; };
    __block NSUInteger writes=0;
    live[@"other"]=@YES;
    Check(NMConfigurationApplyVerified(plan,read,^(NSString *key, BOOL on) {
        writes++;
    })==NMConfigurationWriteConflict && writes==0,@"reject stale previews before the first write");
    live[@"other"]=@NO;
    Check(NMConfigurationApplyVerified(plan,read,^(NSString *key, BOOL on) {
        if ([key isEqualToString:@"z"]) live[key]=@(on);
    })==NMConfigurationWriteRolledBack && [live isEqual:initial],@"failed enable restores disabled switch");
    Check(NMConfigurationApplyVerified(plan,read,^(NSString *key, BOOL on) {
        Check(!on,@"failed disable must prevent enabling the next feature");
    })==NMConfigurationWriteRolledBack,@"rejected disable leaves original intact");
    Check(NMConfigurationApplyVerified(plan,read,^(NSString *key, BOOL on) {
        live[key]=@(on);
        if ([key isEqualToString:@"a"] && on) live[@"other"]=@YES;
    })==NMConfigurationWriteIncomplete,@"unexpected write detected during final readback");
    Check([live isEqual:@{@"a":@NO,@"z":@YES,@"other":@YES}],@"rollback preserves unrelated user changes");
    [live setDictionary:initial];
    Check(NMConfigurationApplyVerified(plan,read,^(NSString *key, BOOL on) {
        if (!on) live[key]=@NO;
    })==NMConfigurationWriteIncomplete,@"failed rollback is not reported as success");
    NMConfigurationPlan *unknown=NMConfigurationMakePlan(@{@"missing":@YES},initial);
    Check(NMConfigurationApplyVerified(unknown,read,^(NSString *key, BOOL on) {
        writes++;
    })==NMConfigurationWriteConflict && writes==0,@"unresolved plan cannot partially apply");
}

static void CheckTestRecovery(void) {
    NSString *suite=[@"NCMEnhance.tests." stringByAppendingString:NSUUID.UUID.UUIDString];
    NSUserDefaults *defaults=[[NSUserDefaults alloc] initWithSuiteName:suite];
    @try {
        NSDictionary *initial=@{@"a":@YES,@"b":@YES,@"c":@NO};
        NMTestConfigurationBackup *first=[[NMTestConfigurationBackup alloc] initWithDefaults:defaults];
        NMTestConfigurationBackup *stale=[[NMTestConfigurationBackup alloc] initWithDefaults:defaults];
        Check(!first.exists && ![first preserveOriginalValues:@{}],@"no empty backups");
        Check(![first preserveOriginalValues:@{@"a":@2}],@"no malformed backups");
        Check([first preserveOriginalValues:initial],@"store before switching");
        NSDictionary *one=NMConfigurationSingleFeaturePlan(@"a",initial).desired;
        NSDictionary *two=NMConfigurationSingleFeaturePlan(@"c",one).desired;
        Check(![stale preserveOriginalValues:one],@"stale preview cannot replace original");
        NMTestConfigurationBackup *next=[[NMTestConfigurationBackup alloc] initWithDefaults:defaults];
        Check(next.exists && [next preserveOriginalValues:one],@"second test reuses recovery point");
        // Drop session objects; read through a separate defaults instance.
        first=nil;
        next=nil;
        NSUserDefaults *reopened=[[NSUserDefaults alloc] initWithSuiteName:suite];
        NMTestConfigurationBackup *recovery=[[NMTestConfigurationBackup alloc] initWithDefaults:reopened];
        NMConfigurationPlan *restore=[recovery restorePlanForValues:two];
        Check([restore.desired isEqual:initial],@"restore first baseline, not previous test target");
        Check([restore.baseline isEqual:two],@"restore preview captures the latest values");
        Check(NMConfigurationConflicts(restore,one).count>0,@"edits invalidate pending restore");
        NSMutableDictionary *expanded=[two mutableCopy];
        expanded[@"later"]=@YES;
        Check(![recovery preserveOriginalValues:expanded],@"cannot extend session to unprotected switches");
        Check([recovery restorePlanForValues:expanded].desired[@"later"]==nil,@"preserve later features");
        Check(![recovery restorePlanForValues: @{@"a":@YES}],@"do not restore a partial registry");
        NMTestConfigurationBackup *old=[[NMTestConfigurationBackup alloc] initWithDefaults:reopened];
        Check([recovery removeIfCurrent],@"clear after verified completion");
        Check([recovery preserveOriginalValues:initial],@"a new test can start with identical values");
        Check(![old removeIfCurrent],@"stale dialog cannot clear a newer session");
        Check([recovery removeIfCurrent] && !recovery.exists,@"explicit discard");
        NSDictionary *paired=@{@"interface.glass_surface":@YES,@"interface.floating_shadow":@NO,@"other":@NO};
        Check([recovery preserveOriginalValues:paired],@"simulate earlier test session");
        NSDictionary *split=@{NMTabGlassID:@NO,NMPlaybarGlassID:@NO,
                              NMTabShadowID:@YES,NMPlaybarShadowID:@NO,@"other":@YES};
        NMConfigurationPlan *upgraded=[recovery restorePlanForValues:split];
        Check([upgraded.desired isEqual:@{NMTabGlassID:@YES,NMPlaybarGlassID:@YES,NMTabShadowID:@NO,
              NMPlaybarShadowID:@NO,@"other":@NO}],@"restore original paired switches after upgrade");
        Check([recovery preserveOriginalValues:split],@"continue older test without replacing its baseline");
        Check([[recovery restorePlanForValues:split].desired isEqual:upgraded.desired],@"continued session retains first backup");
        Check([recovery removeIfCurrent],@"end upgraded test");
        [reopened setObject:@"invalid" forKey:@"NCMEnhance.Settings.SingleFeatureBackup.v1"];
        NMTestConfigurationBackup *invalid=[[NMTestConfigurationBackup alloc] initWithDefaults:reopened];
        Check(invalid.exists && ![invalid restorePlanForValues:initial],@"corrupt backup cannot apply");
        Check(![invalid preserveOriginalValues:initial],@"do not overwrite unreadable backup silently");
        Check([invalid removeIfCurrent],@"explicit removal of unreadable backup");
    } @finally {
        [defaults removePersistentDomainForName:suite];
    }
}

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
        CheckExclusiveSwitching();
        CheckFailedWrites();
        CheckTestRecovery();
        NSLog(@"Configuration plan tests passed (106496 exclusive transitions plus recovery cases)");
    }
    return 0;
}
