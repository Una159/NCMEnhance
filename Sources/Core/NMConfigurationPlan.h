#import <Foundation/Foundation.h>

@interface NMConfigurationPlan : NSObject
@property(nonatomic,copy,readonly) NSDictionary<NSString *,NSNumber *> *baseline;
@property(nonatomic,copy,readonly) NSDictionary<NSString *,NSNumber *> *desired;
@property(nonatomic,copy,readonly) NSArray<NSString *> *changedIdentifiers;
// A plan with unresolved values must not be applied.
@property(nonatomic,copy,readonly) NSArray<NSString *> *unresolvedIdentifiers;
@end

// desired is the set of recognized keys from the validated backup;
// current contains their current boolean values.
FOUNDATION_EXPORT NMConfigurationPlan *NMConfigurationMakePlan(NSDictionary<NSString *,NSNumber *> *desired,
                                                               NSDictionary<NSString *,NSNumber *> *current);
FOUNDATION_EXPORT NSArray<NSString *> *NMConfigurationConflicts(NMConfigurationPlan *plan,
                                                                NSDictionary<NSString *,NSNumber *> *current);

// Builds an inverse plan for keys actually changed by the original plan.
FOUNDATION_EXPORT NMConfigurationPlan *NMConfigurationReversePlan(NMConfigurationPlan *plan);

// An exclusive test is a complete configuration, not a partial import.
FOUNDATION_EXPORT NMConfigurationPlan *NMConfigurationSingleFeaturePlan(
    NSString *identifier, NSDictionary<NSString *,NSNumber *> *current);

typedef NS_ENUM(NSInteger, NMConfigurationWriteResult) {
    NMConfigurationWriteSuccess,
    NMConfigurationWriteConflict,
    NMConfigurationWriteRolledBack,
    NMConfigurationWriteIncomplete,
};

// Compare the complete preview before writing. Disable old switches before
// enabling new ones. Read back the resulting preferences, not visual effects.
FOUNDATION_EXPORT NMConfigurationWriteResult NMConfigurationApplyVerified(
    NMConfigurationPlan *plan,
    NSNumber * (^readValue)(NSString *identifier),
    void (^writeValue)(NSString *identifier, BOOL enabled));

// A separate, persistent recovery point for a sequence of single-feature tests.
// Capture at preview time, then compare again on confirmation on the main thread.
@interface NMTestConfigurationBackup : NSObject
@property(nonatomic,readonly) BOOL exists;
- (instancetype)initWithDefaults:(NSUserDefaults *)defaults;
- (BOOL)isCurrent;
- (BOOL)preserveOriginalValues:(NSDictionary<NSString *,NSNumber *> *)current;
- (NMConfigurationPlan *)restorePlanForValues:(NSDictionary<NSString *,NSNumber *> *)current;
- (BOOL)removeIfCurrent;
@end
