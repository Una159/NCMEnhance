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

BOOL NMInterfaceVerificationIsApproved(NSString *className,NSString *role) {
    return NMVisualApprovalMatches(NMLoad()[NMVisualRecordKey(className,role)],className,role);
}

NSDictionary *NMInterfaceVerificationSnapshot(void) {
    return [NMLoad() copy];
}
