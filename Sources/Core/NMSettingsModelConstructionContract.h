#import <Foundation/Foundation.h>
typedef NS_ENUM(NSUInteger,NMSettingsModelConstructionState){NMSettingsModelConstructionStateUnavailable=0,NMSettingsModelConstructionStateObserved,NMSettingsModelConstructionStateBlocked,NMSettingsModelConstructionStateVerified};
@interface NMSettingsModelConstructionContract:NSObject
@property(nonatomic,copy,readonly) NSString *modelClass;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *initializers;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *actionMembers;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *titleMembers;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *identifierMembers;
@property(nonatomic,assign,readonly) NMSettingsModelConstructionState state;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT NMSettingsModelConstructionContract *NMResolveSettingsModelConstructionContract(NSString *modelClass);
FOUNDATION_EXPORT NSDictionary *NMSettingsArrowModelConstructionSnapshot(void);
