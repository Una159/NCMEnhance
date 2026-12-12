#import "NMExperienceSuppressionEngine.h"
#import "NMExperienceSurfacePolicy.h"
#import "NMExperienceSuppressionStats.h"
#import "NMEventStore.h"
#import <objc/runtime.h>
static const void *NMSuppressionMarker=&NMSuppressionMarker;
@interface NMExperienceSuppressionEngine() @property(nonatomic,strong)dispatch_queue_t queue;@property(nonatomic,strong)NSMutableDictionary *phaseCounts;@property(nonatomic,assign)NSUInteger duplicateSkips;@property(nonatomic,assign)NSUInteger protectedSkips;@end
@implementation NMExperienceSuppressionEngine
+ (instancetype)sharedEngine{static NMExperienceSuppressionEngine *x;static dispatch_once_t once;dispatch_once(&once,^{x=[self new];x.queue=dispatch_queue_create("com.una159.ncmenhance.suppression",DISPATCH_QUEUE_SERIAL);x.phaseCounts=[NSMutableDictionary dictionary];});return x;}
- (BOOL)suppressView:(UIView *)view module:(NSString *)module allowlist:(NSSet *)allowlist phase:(NMSuppressionLifecyclePhase)phase{
 if(!view||!view.window)return NO;NSString *name=NSStringFromClass(view.class);if(![allowlist containsObject:name])return NO;NMExperienceSurfaceDecision *decision=NMEvaluateExperienceSurfaceClass(name);if(!decision.suppress){dispatch_async(self.queue,^{self.protectedSkips++;});NMRecordExperienceSurfaceDecision(decision);return NO;}
 if([objc_getAssociatedObject(view,NMSuppressionMarker) boolValue]){dispatch_async(self.queue,^{self.duplicateSkips++;});return YES;}
 objc_setAssociatedObject(view,NMSuppressionMarker,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);view.hidden=YES;view.userInteractionEnabled=NO;view.alpha=0.0;
 NMRecordExperienceSuppression(module,name);NMRecordExperienceSurfaceDecision(decision);NSString *key=[NSString stringWithFormat:@"%@:%lu",module?:@"unknown",(unsigned long)phase];dispatch_async(self.queue,^{self.phaseCounts[key]=@([self.phaseCounts[key] unsignedIntegerValue]+1);});NMEventRecord(NMEventLevelInfo,@"experience.lifecycle",@"surface suppression applied",@{@"module":module?:@"",@"class":name?:@"",@"phase":@(phase)});return YES;
}
- (void)reassertSuppressionForView:(UIView *)view module:(NSString *)module allowlist:(NSSet *)allowlist phase:(NMSuppressionLifecyclePhase)phase {
 if(!view||!view.window)return; NSString *name=NSStringFromClass(view.class); if(![allowlist containsObject:name])return;
 if([objc_getAssociatedObject(view,NMSuppressionMarker) boolValue]){view.hidden=YES;view.userInteractionEnabled=NO;view.alpha=0.0;return;}
 [self suppressView:view module:module allowlist:allowlist phase:phase];
}
- (NSDictionary *)snapshot{__block NSDictionary *d;dispatch_sync(self.queue,^{d=@{@"phaseCounts":[self.phaseCounts copy],@"duplicateSkips":@(self.duplicateSkips),@"protectedSkips":@(self.protectedSkips)};});return d;}
@end
