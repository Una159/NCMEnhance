#import <Foundation/Foundation.h>

// Only current, independent effects are eligible for a timed preview.
FOUNDATION_EXPORT NSDictionary<NSString *,NSNumber *> *NMVisualFeatureBits(void);
FOUNDATION_EXPORT BOOL NMFeatureRequiresComponentApproval(NSString *identifier);
// availability: 0 unavailable, 1 observed, 2 ready.
FOUNDATION_EXPORT NSString *NMFeatureStatusText(NSString *identifier, BOOL enabled, NSInteger availability);

// Aggregate temporary, in-process view samples into counts only. The output
// contains no view references, geometry, or per-instance identifiers.
FOUNDATION_EXPORT NSDictionary<NSString *,NSDictionary *> *NMVisualLiveMetrics(
    NSDictionary<NSString *,NSString *> *approvedRoles, NSArray<NSDictionary *> *observations);
FOUNDATION_EXPORT NSString *NMFeatureStatusWithVisualSnapshot(NSString *identifier, BOOL enabled,
                                                              NSInteger availability, NSDictionary *snapshot);

// Previously approved entries can be revoked without observing the UI again.
// Only stable, role-compatible observations are offered for a new approval.
FOUNDATION_EXPORT NSDictionary<NSString *,NSArray<NSDictionary *> *> *NMVisualReviewGroups(
    NSArray<NSDictionary *> *candidates, NSDictionary *records);
// A single instance appears in "collecting", never "pending". An unknown
// effect identifier yields no results; only nil requests the unfiltered list.
FOUNDATION_EXPORT NSDictionary<NSString *,NSArray<NSDictionary *> *> *NMVisualReviewGroupsForFeature(
    NSArray<NSDictionary *> *candidates, NSDictionary *records, NSString *identifier);
