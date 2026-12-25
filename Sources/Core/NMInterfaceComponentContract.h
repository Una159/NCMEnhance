#import <Foundation/Foundation.h>
FOUNDATION_EXPORT NSDictionary *NMInterfaceComponentContractSnapshot(void);
FOUNDATION_EXPORT NSArray<NSDictionary *> *NMInterfaceStableCandidates(void);

// The settings inspector keeps its evidence and prior decisions from the
// same read. Saved decisions are not included in diagnostics by this API.
FOUNDATION_EXPORT NSDictionary *NMInterfaceComponentReviewSnapshot(NSString *effectIdentifier);
// Accept only a still-current decision made on the main thread. A previously
// approved class remains revocable even after all observations are cleared.
FOUNDATION_EXPORT BOOL NMInterfaceCommitReviewDecision(NSDictionary *row, NSDictionary *expectedRecord,
                                                       NSUInteger generation, BOOL approve);
// A rejection may only be returned to pending, without authorization.
FOUNDATION_EXPORT BOOL NMInterfaceRestoreRejectedReview(NSDictionary *row, NSDictionary *expectedRecord);
