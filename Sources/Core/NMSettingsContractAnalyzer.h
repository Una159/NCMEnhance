#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, NMSettingsContractRisk) {
    NMSettingsContractRiskUnknown = 0,
    NMSettingsContractRiskLow,
    NMSettingsContractRiskMedium,
    NMSettingsContractRiskHigh,
};

@interface NMSettingsContract : NSObject
@property(nonatomic,copy,readonly) NSString *role;
@property(nonatomic,copy,readonly) NSString *resolvedClassName;
@property(nonatomic,assign,readonly) BOOL available;
@property(nonatomic,copy,readonly) NSArray<NSString *> *initializers;
@property(nonatomic,copy,readonly) NSArray<NSString *> *configurationSelectors;
@property(nonatomic,copy,readonly) NSArray<NSString *> *properties;
@property(nonatomic,copy,readonly) NSArray<NSString *> *ivars;
@property(nonatomic,assign,readonly) BOOL safeForNativeInsertion;
@property(nonatomic,assign,readonly) NMSettingsContractRisk risk;
@property(nonatomic,copy,readonly) NSString *decisionReason;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT NSArray<NMSettingsContract *> *NMAnalyzeSettingsContracts(void);
FOUNDATION_EXPORT NMSettingsContract *NMSettingsContractForRole(NSString *role);
FOUNDATION_EXPORT NSDictionary *NMSettingsContractSnapshot(void);
FOUNDATION_EXPORT NSString *NMSettingsContractRiskTitle(NMSettingsContractRisk risk);
FOUNDATION_EXPORT NSArray<NSString *> *NMSettingsContractWarnings(NMSettingsContract *contract);
