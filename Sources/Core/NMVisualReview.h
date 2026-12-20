#pragma once
#import <Foundation/Foundation.h>

// Human observations are separate from the adapter's mounting evidence.
// These are the only two findings with special semantics. Other valid
// choices describe a problem, not its suspected cause.
FOUNDATION_EXPORT NSString *const NMVisualFindingPending;
FOUNDATION_EXPORT NSString *const NMVisualFindingNormal;
FOUNDATION_EXPORT const NSUInteger NMVisualReviewClassLimit;

FOUNDATION_EXPORT NSArray<NSString *> *NMVisualReviewIdentifiers(void);
// Newest target first within an effect. Group results never stand in for
// a class, even when just one class was eligible at the time of the test.
FOUNDATION_EXPORT NSArray<NSDictionary *> *NMVisualReviewEntries(NSDictionary *review, NSString *identifier);
typedef NS_ENUM(NSUInteger, NMVisualReviewFilter) {
    NMVisualReviewFilterAll,
    NMVisualReviewFilterPending,
    NMVisualReviewFilterIssues,
};

// Calculate the table, counts and share selection from the same snapshot.
// Only the unfiltered list keeps placeholders for untested effects.
@interface NMVisualReviewList : NSObject
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *rows;
@property(nonatomic,copy,readonly) NSString *summary;
@property(nonatomic,readonly) NSUInteger recordCount;
- (instancetype)initWithReview:(NSDictionary *)review filter:(NMVisualReviewFilter)filter;
- (NSString *)reportWithTitles:(NSDictionary<NSString *,NSString *> *)titles environment:(NSDictionary *)environment;
@end

FOUNDATION_EXPORT NSString *NMVisualReviewScopeText(NSDictionary *record);
FOUNDATION_EXPORT NSString *NMVisualCoverageText(NSDictionary *record);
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
