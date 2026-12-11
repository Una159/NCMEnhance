#import <Foundation/Foundation.h>
@interface NMSettingsActionContract:NSObject
@property(nonatomic,copy,readonly)NSString *modelClass;
@property(nonatomic,copy,readonly)NSArray<NSDictionary *> *candidates;
@property(nonatomic,assign,readonly)BOOL blockCandidateObserved;
@property(nonatomic,assign,readonly)BOOL targetActionCandidateObserved;
@property(nonatomic,copy,readonly)NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT NMSettingsActionContract *NMResolveSettingsActionContract(NSString *modelClass);
