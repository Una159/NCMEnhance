#import "NMInterfaceVerificationStore.h"
#import "NMEventStore.h"
#import "NMVisualSession.h"
#import "../Features/NMInterfaceVisualAdapter.h"

static NSString *const NMInterfaceVerificationDefaultsKey=@"NCMEnhance.InterfaceVerification.v1";

static NSDictionary *NMLoad(void) {
    return [NSUserDefaults.standardUserDefaults dictionaryForKey:NMInterfaceVerificationDefaultsKey] ?: @{};
}

void NMInterfaceVerificationRecord(NSString *className, NSString *role, BOOL approved, NSString *evidence) {
    if (!className.length || !role.length) return;
    NSMutableDictionary *entries=[NMLoad() mutableCopy];
    entries[NMVisualRecordKey(className,role)]=@{@"class":className,@"role":role,@"approved":@(approved),
        @"evidence":evidence ?: @"",@"updatedAt":@([NSDate date].timeIntervalSince1970)};
    [NSUserDefaults.standardUserDefaults setObject:entries forKey:NMInterfaceVerificationDefaultsKey];
    NMInterfaceVisualAdapterApprovalsChanged();
    NMEventRecord(NMEventLevelInfo,@"interface.verification",
                  approved ? @"component approved" : @"component rejected",@{@"class":className,@"role":role});
}

BOOL NMInterfaceVerificationReconsider(NSString *className, NSString *role, NSDictionary *expectedRecord) {
    if (!NSThread.isMainThread || ![NMVisualRoleForClassName(className) isEqual:role]) return NO;
    NSMutableDictionary *entries=[NMLoad() mutableCopy];
    NSString *key=NMVisualRecordKey(className,role);
    NSDictionary *current=entries[key];
    if (!NMVisualDenialMatches(current,className,role) ||
        NMVisualReviewIsPending(current,className,role) || ![current isEqual:expectedRecord]) return NO;
    NSMutableDictionary *pending=[current mutableCopy];
    pending[@"reviewPending"]=@YES;
    pending[@"updatedAt"]=@([NSDate date].timeIntervalSince1970);
    pending[@"evidence"]=@"restored to pending review; explicit confirmation required";
    entries[key]=[pending copy];
    [NSUserDefaults.standardUserDefaults setObject:entries forKey:NMInterfaceVerificationDefaultsKey];
    NMInterfaceVisualAdapterApprovalsChanged();
    NMEventRecord(NMEventLevelInfo,@"interface.verification",@"component restored to pending review",
                  @{@"class":className,@"role":role});
    return YES;
}

BOOL NMInterfaceVerificationIsApproved(NSString *className,NSString *role) {
    return NMVisualApprovalMatches(NMLoad()[NMVisualRecordKey(className,role)],className,role);
}

NSDictionary *NMInterfaceVerificationSnapshot(void) {
    return [NMLoad() copy];
}
