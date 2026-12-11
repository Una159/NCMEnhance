#import "NMNativeInvocationGuard.h"
#import <objc/runtime.h>
@implementation NMNativeInvocationGuard
+ (NSDictionary *)validateClass:(NSString *)className selector:(NSString *)selector expectedObjectArguments:(NSRange)range requireObjectReturn:(BOOL)requireObjectReturn{
 NSMutableArray *blockers=[NSMutableArray array];Class cls=NSClassFromString(className);Method method=cls?class_getInstanceMethod(cls,NSSelectorFromString(selector)):NULL;
 if(!cls)[blockers addObject:@"runtime class unavailable"];if(cls&&!method)[blockers addObject:@"selector unavailable"];
 NSUInteger argc=0;BOOL objectArgs=NO,objectReturn=NO;NSString *encoding=@"";
 if(method){const char *types=method_getTypeEncoding(method);encoding=types?@(types):@"";NSMethodSignature *sig=types?[NSMethodSignature signatureWithObjCTypes:types]:nil;argc=sig.numberOfArguments>=2?sig.numberOfArguments-2:0;objectArgs=YES;for(NSUInteger i=2;i<sig.numberOfArguments;i++){const char *t=[sig getArgumentTypeAtIndex:i];while(strchr("rnNoORV",*t))t++;if(*t!='@'){objectArgs=NO;break;}}const char *ret=sig.methodReturnType;while(strchr("rnNoORV",*ret))ret++;objectReturn=*ret=='@';}
 if(method&&!NSLocationInRange(argc,range))[blockers addObject:@"argument count outside approved range"];
 if(method&&!objectArgs)[blockers addObject:@"non-object argument detected"];
 if(method&&requireObjectReturn&&!objectReturn)[blockers addObject:@"object return required"];
 return @{@"class":className?:@"",@"selector":selector?:@"",@"encoding":encoding,@"argumentCount":@(argc),@"objectArgumentsOnly":@(objectArgs),@"objectReturn":@(objectReturn),@"safe":@(blockers.count==0),@"blockers":blockers};
}
@end
