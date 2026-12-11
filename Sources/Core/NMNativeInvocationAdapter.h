#import <Foundation/Foundation.h>
@class NMNativeMutationPlan;
@interface NMNativeInvocationAdapter:NSObject
+ (NSDictionary *)prepareInvocationForPlan:(NMNativeMutationPlan *)plan host:(id)host;
+ (BOOL)canExecutePlan:(NMNativeMutationPlan *)plan host:(id)host reason:(NSString **)reason;
@end
