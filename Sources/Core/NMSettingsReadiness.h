#import <UIKit/UIKit.h>

typedef NS_ENUM(NSUInteger, NMSettingsReadinessState) {
    NMSettingsReadinessStateUnavailable = 0,
    NMSettingsReadinessStateObserving,
    NMSettingsReadinessStateCandidate,
    NMSettingsReadinessStateBlocked,
    NMSettingsReadinessStateVerified,
};

@interface NMSettingsReadinessReport : NSObject
@property(nonatomic,assign,readonly) NMSettingsReadinessState state;
@property(nonatomic,copy,readonly) NSString *hostClass;
@property(nonatomic,assign,readonly) BOOL knownHost;
@property(nonatomic,assign,readonly) BOOL listContainerObserved;
@property(nonatomic,assign,readonly) BOOL nativeCellObserved;
@property(nonatomic,assign,readonly) BOOL modelObserved;
@property(nonatomic,assign,readonly) BOOL sectionContractObserved;
@property(nonatomic,assign,readonly) BOOL initializerABICompatible;
@property(nonatomic,assign,readonly) BOOL configurationABICompatible;
@property(nonatomic,assign,readonly) BOOL modelConstructionVerified;
@property(nonatomic,assign,readonly) BOOL sectionMutationVerified;
@property(nonatomic,assign,readonly) BOOL runtimeDriftDetected;
@property(nonatomic,assign,readonly) BOOL highRiskRuntimeDrift;
@property(nonatomic,assign,readonly) BOOL fingerprintComplete;
@property(nonatomic,assign,readonly) BOOL verifiedProfileMatched;
@property(nonatomic,assign,readonly) BOOL readyForCellConstruction;
@property(nonatomic,assign,readonly) BOOL readyForNativeInsertion;
@property(nonatomic,copy,readonly) NSArray<NSString *> *evidence;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
@property(nonatomic,copy,readonly) NSDictionary *components;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT NMSettingsReadinessReport *NMEvaluateSettingsReadiness(UIViewController *host,
                                                                        NSString *verifiedInitializer,
                                                                        NSString *verifiedCellClass,
                                                                        NSString *verifiedModelClass,
                                                                        NSString *verifiedSectionMutationSelector);
FOUNDATION_EXPORT NSString *NMSettingsReadinessStateTitle(NMSettingsReadinessState state);
