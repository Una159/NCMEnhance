#import <Foundation/Foundation.h>

FOUNDATION_EXPORT BOOL NMFeatureRequiresComponentApproval(NSString *identifier);
// availability: 0 unavailable, 1 observed, 2 ready.
FOUNDATION_EXPORT NSString *NMFeatureStatusText(NSString *identifier, BOOL enabled, NSInteger availability);
