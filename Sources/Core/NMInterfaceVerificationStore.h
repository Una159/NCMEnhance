#import <Foundation/Foundation.h>
FOUNDATION_EXPORT void NMInterfaceVerificationRecord(NSString *className, NSString *role, BOOL approved, NSString *evidence);
FOUNDATION_EXPORT BOOL NMInterfaceVerificationIsApproved(NSString *className, NSString *role);
FOUNDATION_EXPORT NSDictionary *NMInterfaceVerificationSnapshot(void);
