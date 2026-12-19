#pragma once
#import <Foundation/Foundation.h>

// Human observations are separate from the adapter's mounting evidence.
// These are the only two findings with special semantics. Other valid
// choices describe a problem, not its suspected cause.
FOUNDATION_EXPORT NSString *const NMVisualFindingPending;
FOUNDATION_EXPORT NSString *const NMVisualFindingNormal;

FOUNDATION_EXPORT NSArray<NSString *> *NMVisualReviewIdentifiers(void);
FOUNDATION_EXPORT NSArray<NSString *> *NMVisualFindingChoices(NSDictionary *record);
FOUNDATION_EXPORT NSString *NMVisualFindingTitle(NSString *finding);
FOUNDATION_EXPORT NSString *NMVisualEvidenceSummary(NSDictionary *record);
FOUNDATION_EXPORT NSString *NMVisualElapsedText(NSDictionary *record);
FOUNDATION_EXPORT NSString *NMVisualReviewSummary(NSDictionary *review);

// Only for an explicit share action. No diagnostic dump, runtime names,
// screenshots, event text, preferences, or other app data are included.
// titles must come from the plugin's built-in registry.
FOUNDATION_EXPORT NSString *NMVisualReviewReport(
    NSDictionary *review, NSDictionary<NSString *,NSString *> *titles, NSDictionary *environment);
