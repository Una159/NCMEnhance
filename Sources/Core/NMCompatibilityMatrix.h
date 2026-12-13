#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, NMCapabilityState) {
    NMCapabilityStateUnavailable = 0,
    NMCapabilityStateObserved,
    NMCapabilityStateVerified,
};

@interface NMCapability : NSObject
@property(nonatomic,copy,readonly) NSString *identifier;
@property(nonatomic,copy,readonly) NSString *title;
@property(nonatomic,copy,readonly) NSString *detail;
@property(nonatomic,assign,readonly) NMCapabilityState state;
@property(nonatomic,copy,readonly) NSArray<NSString *> *runtimeClasses;
@property(nonatomic,copy,readonly) NSArray<NSString *> *selectors;
- (instancetype)initWithIdentifier:(NSString *)identifier
                             title:(NSString *)title
                            detail:(NSString *)detail
                             state:(NMCapabilityState)state
                    runtimeClasses:(NSArray<NSString *> *)runtimeClasses
                         selectors:(NSArray<NSString *> *)selectors;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT NSArray<NMCapability *> *NMCompatibilityCapabilities(void);
FOUNDATION_EXPORT NMCapability *NMCompatibilityCapability(NSString *identifier);
FOUNDATION_EXPORT NSDictionary *NMCompatibilityMatrixSnapshot(void);
FOUNDATION_EXPORT NSDictionary *NMCompatibilityGateSnapshot(void);
FOUNDATION_EXPORT NSDictionary *NMCompatibilityGateTrendSnapshot(void);
FOUNDATION_EXPORT BOOL NMCompatibilityGatePersistCurrentSnapshotIfHealthy(void);
FOUNDATION_EXPORT NSString *NMCapabilityStateTitle(NMCapabilityState state);
