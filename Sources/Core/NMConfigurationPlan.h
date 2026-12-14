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
