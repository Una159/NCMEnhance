#import <Foundation/Foundation.h>
typedef NS_ENUM(NSUInteger,NMExperienceSurfaceKind){NMExperienceSurfaceKindUnknown=0,NMExperienceSurfaceKindAdvertising,NMExperienceSurfaceKindMarketing,NMExperienceSurfaceKindGuide,NMExperienceSurfaceKindProtected};
@interface NMExperienceSurfaceDecision:NSObject
@property(nonatomic,copy,readonly) NSString *className;
@property(nonatomic,assign,readonly) NMExperienceSurfaceKind kind;
@property(nonatomic,assign,readonly) BOOL suppress;
@property(nonatomic,copy,readonly) NSString *reason;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT NMExperienceSurfaceDecision *NMEvaluateExperienceSurfaceClass(NSString *className);
FOUNDATION_EXPORT NSDictionary *NMExperienceSurfacePolicySnapshot(void);
FOUNDATION_EXPORT void NMRecordExperienceSurfaceDecision(NMExperienceSurfaceDecision *decision);
