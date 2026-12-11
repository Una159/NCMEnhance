#import <Foundation/Foundation.h>
#import "NMRuntimeFingerprint.h"

@interface NMSettingsContractProfile : NSObject
@property(nonatomic,copy,readonly) NSString *fingerprint;
@property(nonatomic,copy,readonly) NSString *appVersion;
@property(nonatomic,copy,readonly) NSString *buildVersion;
@property(nonatomic,copy,readonly) NSString *initializerSelector;
@property(nonatomic,copy,readonly) NSString *cellClass;
@property(nonatomic,copy,readonly) NSString *modelClass;
@property(nonatomic,copy,readonly) NSString *sectionMutationSelector;
@property(nonatomic,assign,readonly) BOOL verified;
@property(nonatomic,copy,readonly) NSDate *verifiedAt;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT void NMRegisterVerifiedSettingsContract(NMRuntimeFingerprint *fingerprint,NSString *initializer,NSString *cellClass,NSString *modelClass,NSString *sectionMutationSelector);
FOUNDATION_EXPORT NMSettingsContractProfile *NMSettingsContractProfileForCurrentRuntime(void);
FOUNDATION_EXPORT NSDictionary *NMSettingsContractRegistrySnapshot(void);
FOUNDATION_EXPORT void NMClearSettingsContractRegistry(void);
