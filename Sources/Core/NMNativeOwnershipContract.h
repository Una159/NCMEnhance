#import <Foundation/Foundation.h>
typedef NS_ENUM(NSUInteger,NMNativeOwnershipConfidence){NMNativeOwnershipConfidenceUnknown=0,NMNativeOwnershipConfidenceObserved,NMNativeOwnershipConfidenceVerified};
@interface NMNativeOwnershipContract:NSObject
@property(nonatomic,copy,readonly) NSString *ownerClass;
@property(nonatomic,copy,readonly) NSString *selector;
@property(nonatomic,assign,readonly) NSUInteger argumentCount;
@property(nonatomic,copy,readonly) NSArray<NSString *> *argumentTypes;
@property(nonatomic,assign,readonly) NMNativeOwnershipConfidence confidence;
@property(nonatomic,assign,readonly) BOOL objectArgumentsOnly;
@property(nonatomic,assign,readonly) BOOL safeForInvocation;
@property(nonatomic,copy,readonly) NSArray<NSString *> *blockers;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT NMNativeOwnershipContract *NMResolveNativeOwnershipContract(NSString *ownerClass,NSString *selector,NSUInteger expectedArguments);
