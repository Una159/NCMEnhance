#import <Foundation/Foundation.h>
@interface NMNativeInvocationGuard:NSObject
+ (NSDictionary *)validateClass:(NSString *)className selector:(NSString *)selector expectedObjectArguments:(NSRange)range requireObjectReturn:(BOOL)requireObjectReturn;
@end
