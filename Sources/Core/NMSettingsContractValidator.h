#import <Foundation/Foundation.h>
#import "NMRuntimeIntrospection.h"

typedef NS_ENUM(NSUInteger, NMSettingsInvocationShape) {
    NMSettingsInvocationShapeUnknown = 0,
    NMSettingsInvocationShapeNoArguments,
    NMSettingsInvocationShapeOneObjectArgument,
    NMSettingsInvocationShapeTwoObjectArguments,
    NMSettingsInvocationShapePrimitiveOrMixedArguments,
};

typedef NS_ENUM(NSUInteger, NMSettingsValidationState) {
    NMSettingsValidationStateMissing = 0,
    NMSettingsValidationStateObserved,
    NMSettingsValidationStateCompatible,
    NMSettingsValidationStateBlocked,
};

@interface NMSettingsMethodValidation : NSObject
@property(nonatomic,copy,readonly) NSString *className;
@property(nonatomic,copy,readonly) NSString *selectorName;
@property(nonatomic,copy,readonly) NSString *typeEncoding;
@property(nonatomic,assign,readonly) NSUInteger argumentCount;
@property(nonatomic,assign,readonly) NMSettingsInvocationShape invocationShape;
@property(nonatomic,assign,readonly) NMSettingsValidationState state;
@property(nonatomic,assign,readonly) BOOL objectReturnType;
@property(nonatomic,assign,readonly) BOOL objectArgumentsOnly;
@property(nonatomic,assign,readonly) BOOL swiftRuntimeClass;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end

@interface NMSettingsContractValidationResult : NSObject
@property(nonatomic,copy,readonly) NSString *role;
@property(nonatomic,copy,readonly) NSString *className;
@property(nonatomic,assign,readonly) BOOL available;
@property(nonatomic,assign,readonly) BOOL safeToObserve;
@property(nonatomic,assign,readonly) BOOL safeToInvoke;
@property(nonatomic,copy,readonly) NSArray<NMSettingsMethodValidation *> *initializers;
@property(nonatomic,copy,readonly) NSArray<NMSettingsMethodValidation *> *configurationMethods;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT NMSettingsMethodValidation *NMValidateSettingsMethod(
    NMRuntimeClassInfo *classInfo,
    NMRuntimeMethodInfo *method
);
FOUNDATION_EXPORT NMSettingsContractValidationResult *NMValidateSettingsContractRole(NSString *role);
FOUNDATION_EXPORT NSArray<NMSettingsContractValidationResult *> *NMValidateAllSettingsContracts(void);
FOUNDATION_EXPORT NSDictionary *NMSettingsContractValidationSnapshot(void);
FOUNDATION_EXPORT NSString *NMSettingsInvocationShapeTitle(NMSettingsInvocationShape shape);
FOUNDATION_EXPORT NSString *NMSettingsValidationStateTitle(NMSettingsValidationState state);
