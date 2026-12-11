#import "NMSettingsSectionObjectShape.h"
#import <objc/runtime.h>
@interface NMSettingsSectionObjectShape() @property(nonatomic,copy,readwrite)NSString *ownerClass;@property(nonatomic,copy,readwrite)NSString *selector;@property(nonatomic,copy,readwrite)NSArray *arguments;@property(nonatomic,copy,readwrite)NSString *returnType;@property(nonatomic,assign,readwrite)BOOL objectOnly;@property(nonatomic,assign,readwrite)BOOL exactOwnershipVerified;@property(nonatomic,copy,readwrite)NSArray *blockers;@end
@implementation NMSettingsSectionObjectShape
- (NSDictionary *)dictionaryRepresentation{return @{@"ownerClass":self.ownerClass?:@"",@"selector":self.selector?:@"",@"arguments":self.arguments?:@[],@"returnType":self.returnType?:@"",@"objectOnly":@(self.objectOnly),@"exactOwnershipVerified":@(self.exactOwnershipVerified),@"blockers":self.blockers?:@[]};}
@end
static const char *NMQ(const char *t){while(t&&*t&&strchr("rnNoORV",*t))t++;return t;}
NMSettingsSectionObjectShape *NMResolveSettingsSectionObjectShape(NSString *owner,NSString *selector){
 NMSettingsSectionObjectShape *s=[NMSettingsSectionObjectShape new];s.ownerClass=owner?:@"";s.selector=selector?:@"";NSMutableArray *args=[NSMutableArray array],*b=[NSMutableArray array];Class cls=NSClassFromString(owner);Method m=cls?class_getInstanceMethod(cls,NSSelectorFromString(selector)):NULL;if(!m){s.arguments=@[];s.blockers=@[@"runtime mutation selector unavailable"];return s;}
 NSMethodSignature *sig=[NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(m)];s.objectOnly=YES;for(NSUInteger i=2;i<sig.numberOfArguments;i++){const char *t=NMQ([sig getArgumentTypeAtIndex:i]);NSString *enc=t?@(t):@"";BOOL obj=t&&*t=='@';[args addObject:@{@"index":@(i-2),@"encoding":enc,@"object":@(obj)}];if(!obj)s.objectOnly=NO;}const char *r=NMQ(sig.methodReturnType);s.returnType=r?@(r):@"";s.arguments=args;if(!s.objectOnly)[b addObject:@"mutation contains non-object arguments"];[b addObject:@"exact object identity and retention semantics require captured device invocation evidence"];s.exactOwnershipVerified=NO;s.blockers=b;return s;
}
