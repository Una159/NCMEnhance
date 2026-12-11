#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, NMSettingsSectionContractState) {
    NMSettingsSectionContractStateUnavailable = 0,
    NMSettingsSectionContractStateObserved,
    NMSettingsSectionContractStateCandidate,
    NMSettingsSectionContractStateBlocked,
};

@interface NMSettingsSectionMethod : NSObject
@property(nonatomic,copy,readonly) NSString *ownerClass;
@property(nonatomic,copy,readonly) NSString *selector;
@property(nonatomic,copy,readonly) NSString *typeEncoding;
@property(nonatomic,copy,readonly) NSString *semanticRole;
@property(nonatomic,assign,readonly) NSUInteger argumentCount;
@property(nonatomic,assign,readonly) BOOL readOnlyCandidate;
@property(nonatomic,assign,readonly) BOOL mutationCandidate;
@property(nonatomic,assign,readonly) BOOL safeToObserve;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end

@interface NMSettingsSectionContract : NSObject
@property(nonatomic,assign,readonly) NMSettingsSectionContractState state;
@property(nonatomic,copy,readonly) NSArray<NSString *> *runtimeClasses;
@property(nonatomic,copy,readonly) NSArray<NMSettingsSectionMethod *> *methods;
@property(nonatomic,copy,readonly) NSArray<NSString *> *readSelectors;
@property(nonatomic,copy,readonly) NSArray<NSString *> *mutationSelectors;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
@property(nonatomic,assign,readonly) BOOL mayObserve;
@property(nonatomic,assign,readonly) BOOL mayMutate;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT NMSettingsSectionContract *NMResolveSettingsSectionContract(void);
FOUNDATION_EXPORT NSDictionary *NMSettingsSectionContractSnapshot(void);
FOUNDATION_EXPORT NSString *NMSettingsSectionContractStateTitle(NMSettingsSectionContractState state);
