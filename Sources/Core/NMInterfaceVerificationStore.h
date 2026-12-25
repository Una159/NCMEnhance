#import <Foundation/Foundation.h>
FOUNDATION_EXPORT void NMInterfaceVerificationRecord(NSString *className, NSString *role, BOOL approved, NSString *evidence);
FOUNDATION_EXPORT BOOL NMInterfaceVerificationIsApproved(NSString *className, NSString *role);
FOUNDATION_EXPORT NSDictionary *NMInterfaceVerificationSnapshot(void);
// Restore a current rejection to pending review without lifting its deny gate.
FOUNDATION_EXPORT BOOL NMInterfaceVerificationReconsider(NSString *className, NSString *role,
                                                         NSDictionary *expectedRecord);
