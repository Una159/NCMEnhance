#import <Foundation/Foundation.h>

typedef NS_ENUM(NSUInteger, NMSettingsModelRole) {
    NMSettingsModelRoleUnknown = 0,
    NMSettingsModelRoleArrow,
    NMSettingsModelRoleSwitch,
    NMSettingsModelRoleGenericCell,
    NMSettingsModelRoleSectionHeaderFooter,
    NMSettingsModelRoleTimer,
    NMSettingsModelRoleInoperable,
};

@interface NMSettingsModelCandidate : NSObject
@property(nonatomic,copy,readonly) NSString *requestedName;
@property(nonatomic,copy,readonly) NSString *resolvedName;
@property(nonatomic,assign,readonly) NMSettingsModelRole role;
@property(nonatomic,assign,readonly) BOOL available;
@property(nonatomic,assign,readonly) BOOL swiftRuntimeClass;
@property(nonatomic,copy,readonly) NSArray<NSString *> *properties;
@property(nonatomic,copy,readonly) NSArray<NSString *> *ivars;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *methods;
@property(nonatomic,copy,readonly) NSArray<NSString *> *semanticFields;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end

@interface NMSettingsModelResolution : NSObject
@property(nonatomic,copy,readonly) NSArray<NMSettingsModelCandidate *> *candidates;
@property(nonatomic,copy,readonly) NSArray<NSString *> *availableClasses;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
@property(nonatomic,assign,readonly) BOOL mayObserve;
@property(nonatomic,assign,readonly) BOOL mayConstruct;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT NSArray<NSString *> *NMSettingsKnownModelClassNames(void);
FOUNDATION_EXPORT NMSettingsModelResolution *NMResolveSettingsModels(void);
FOUNDATION_EXPORT NSDictionary *NMSettingsModelResolutionSnapshot(void);
FOUNDATION_EXPORT NSString *NMSettingsModelRoleTitle(NMSettingsModelRole role);
