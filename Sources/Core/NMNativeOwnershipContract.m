#import "NMNativeOwnershipContract.h"
#import <objc/runtime.h>
@interface NMNativeOwnershipContract() @property(nonatomic,copy,readwrite)NSString *ownerClass;@property(nonatomic,copy,readwrite)NSString *selector;@property(nonatomic,assign,readwrite)NSUInteger argumentCount;@property(nonatomic,copy,readwrite)NSArray *argumentTypes;@property(nonatomic,assign,readwrite)NMNativeOwnershipConfidence confidence;@property(nonatomic,assign,readwrite)BOOL objectArgumentsOnly;@property(nonatomic,assign,readwrite)BOOL safeForInvocation;@property(nonatomic,copy,readwrite)NSArray *blockers;@end
@implementation NMNativeOwnershipContract
- (NSDictionary *)dictionaryRepresentation{return @{@"ownerClass":self.ownerClass?:@"",@"selector":self.selector?:@"",@"argumentCount":@(self.argumentCount),@"argumentTypes":self.argumentTypes?:@[],@"confidence":@(self.confidence),@"objectArgumentsOnly":@(self.objectArgumentsOnly),@"safeForInvocation":@(self.safeForInvocation),@"blockers":self.blockers?:@[]};}
@end
static const char *NMSkipQualifiers(const char *t){while(t&&*t&&strchr("rnNoORV",*t))t++;return t;}
NMNativeOwnershipContract *NMResolveNativeOwnershipContract(NSString *owner,NSString *selector,NSUInteger expected){
 NMNativeOwnershipContract *c=[NMNativeOwnershipContract new];c.ownerClass=owner?:@"";c.selector=selector?:@"";NSMutableArray *b=[NSMutableArray array],*types=[NSMutableArray array];Class cls=NSClassFromString(owner);Method m=cls?class_getInstanceMethod(cls,NSSelectorFromString(selector)):NULL;
 if(!cls)[b addObject:@"owner runtime class unavailable"];if(cls&&!m)[b addObject:@"selector unavailable on owner"];
 if(m){NSMethodSignature *sig=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)];c.argumentCount=sig.numberOfArguments>=2?sig.numberOfArguments-2:0;c.objectArgumentsOnly=YES;for(NSUInteger i=2;i<sig.numberOfArguments;i++){const char *t=NMSkipQualifiers([sig getArgumentTypeAtIndex:i]);NSString *type=t?@(t):@"";[types addObject:type];if(!t||*t!='@')c.objectArgumentsOnly=NO;}if(c.argumentCount!=expected)[b addObject:@"argument count differs from verified contract"];if(!c.objectArgumentsOnly)[b addObject:@"primitive or mixed argument ownership requires explicit adapter"];}
 c.argumentTypes=types;c.confidence=b.count?NMNativeOwnershipConfidenceObserved:NMNativeOwnershipConfidenceVerified;c.safeForInvocation=b.count==0; c.blockers=b;return c;
}
