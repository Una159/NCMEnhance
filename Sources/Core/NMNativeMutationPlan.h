#import <Foundation/Foundation.h>
@class NMSettingsContractProfile;
typedef NS_ENUM(NSUInteger,NMNativeMutationPlanState){NMNativeMutationPlanStateUnavailable=0,NMNativeMutationPlanStateObserved,NMNativeMutationPlanStateBlocked,NMNativeMutationPlanStateExecutable};
@interface NMNativeMutationPlan:NSObject
@property(nonatomic,assign,readonly) NMNativeMutationPlanState state;
@property(nonatomic,copy,readonly) NSString *fingerprint;
@property(nonatomic,copy,readonly) NSString *cellClass;
@property(nonatomic,copy,readonly) NSString *modelClass;
@property(nonatomic,copy,readonly) NSString *initializerSelector;
@property(nonatomic,copy,readonly) NSString *sectionMutationSelector;
@property(nonatomic,copy,readonly) NSString *initializerEncoding;
@property(nonatomic,copy,readonly) NSString *mutationEncoding;
@property(nonatomic,assign,readonly) BOOL initializerObjectSafe;
@property(nonatomic,assign,readonly) BOOL mutationObjectSafe;
@property(nonatomic,copy,readonly) NSArray<NSString *> *evidence;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT NMNativeMutationPlan *NMBuildNativeMutationPlan(NMSettingsContractProfile *profile);
FOUNDATION_EXPORT NSString *NMNativeMutationPlanStateTitle(NMNativeMutationPlanState state);
