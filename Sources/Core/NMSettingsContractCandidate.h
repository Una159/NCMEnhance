#import <Foundation/Foundation.h>
typedef NS_ENUM(NSUInteger,NMContractCandidateState){NMContractCandidateStateUnavailable=0,NMContractCandidateStateIncomplete,NMContractCandidateStateReviewable,NMContractCandidateStateVerified};
@interface NMSettingsContractCandidate:NSObject
@property(nonatomic,assign,readonly)NMContractCandidateState state;
@property(nonatomic,copy,readonly)NSString *fingerprint;
@property(nonatomic,copy,readonly)NSString *modelClass;
@property(nonatomic,copy,readonly)NSString *cellClass;
@property(nonatomic,copy,readonly)NSString *initializerSelector;
@property(nonatomic,copy,readonly)NSString *sectionOwnerClass;
@property(nonatomic,copy,readonly)NSString *sectionMutationSelector;
@property(nonatomic,copy,readonly)NSArray<NSDictionary *> *actionCandidates;
@property(nonatomic,copy,readonly)NSArray<NSString *> *evidence;
@property(nonatomic,copy,readonly)NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT NMSettingsContractCandidate *NMBuildSettingsContractCandidate(void);
