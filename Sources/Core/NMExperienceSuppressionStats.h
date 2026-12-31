#import <Foundation/Foundation.h>
FOUNDATION_EXPORT void NMRecordExperienceSuppression(NSString *module,NSString *className);
FOUNDATION_EXPORT NSDictionary *NMExperienceSuppressionStatistics(void);
FOUNDATION_EXPORT void NMClearExperienceSuppressionStatistics(void);

// Aggregate counters only. No view references or event history.
FOUNDATION_EXPORT void NMCountAdOutcome(NSString *module, NSString *name, NSString *outcome);
FOUNDATION_EXPORT NSDictionary *NMAdOutcomeSnapshot(void);
