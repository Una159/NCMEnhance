#import "NMExperienceSurfacePolicy.h"
#import "NMEventStore.h"
static NSSet *NMProtectedTokens(void){static NSSet *s;static dispatch_once_t once;dispatch_once(&once,^{s=[NSSet setWithArray:@[@"login",@"account",@"auth",@"security",@"permission",@"privacy",@"payment",@"pay",@"purchase",@"subscription",@"vip",@"captcha",@"verify",@"consent"]];});return s;}
static NSSet *NMAdTokens(void){static NSSet *s;static dispatch_once_t once;dispatch_once(&once,^{s=[NSSet setWithArray:@[@"stad",@"splashad",@"rewardad",@"advert",@"adbanner"]];});return s;}
static NSSet *NMMarketingTokens(void){static NSSet *s;static dispatch_once_t once;dispatch_once(&once,^{s=[NSSet setWithArray:@[@"starpop",@"milestone",@"purchasedguide",@"sidebarguide",@"avatarframeguide"]];});return s;}
static NSSet *NMGuideTokens(void){static NSSet *s;static dispatch_once_t once;dispatch_once(&once,^{s=[NSSet setWithArray:@[@"guidepopup",@"guideview"]];});return s;}
@interface NMExperienceSurfaceDecision() @property(nonatomic,copy,readwrite) NSString *className;@property(nonatomic,assign,readwrite) NMExperienceSurfaceKind kind;@property(nonatomic,assign,readwrite) BOOL suppress;@property(nonatomic,copy,readwrite) NSString *reason;@end
@implementation NMExperienceSurfaceDecision
- (NSDictionary *)dictionaryRepresentation{return @{@"className":self.className?:@"",@"kind":@(self.kind),@"suppress":@(self.suppress),@"reason":self.reason?:@""};}
@end
static BOOL NMContainsToken(NSString *lower,NSSet *tokens){for(NSString *t in tokens)if([lower containsString:t])return YES;return NO;}
NMExperienceSurfaceDecision *NMEvaluateExperienceSurfaceClass(NSString *name){
 NMExperienceSurfaceDecision *d=[NMExperienceSurfaceDecision new];d.className=name?:@"";NSString *lower=d.className.lowercaseString;
 if(NMContainsToken(lower,NMProtectedTokens())){d.kind=NMExperienceSurfaceKindProtected;d.suppress=NO;d.reason=@"protected account/payment/security surface";return d;}
 if(NMContainsToken(lower,NMAdTokens())){d.kind=NMExperienceSurfaceKindAdvertising;d.suppress=YES;d.reason=@"recognized advertising surface";return d;}
 if(NMContainsToken(lower,NMMarketingTokens())){d.kind=NMExperienceSurfaceKindMarketing;d.suppress=YES;d.reason=@"recognized marketing surface";return d;}
 if(NMContainsToken(lower,NMGuideTokens())){d.kind=NMExperienceSurfaceKindGuide;d.suppress=YES;d.reason=@"recognized nonessential guide surface";return d;}
 d.kind=NMExperienceSurfaceKindUnknown;d.suppress=NO;d.reason=@"unclassified surface";return d;
}
void NMRecordExperienceSurfaceDecision(NMExperienceSurfaceDecision *d){if(!d)return;NMEventRecord(NMEventLevelInfo,@"experience.surface",d.suppress?@"surface suppressed":@"surface observed",[d dictionaryRepresentation]);}
NSDictionary *NMExperienceSurfacePolicySnapshot(void){return @{@"protectedTokens":NMProtectedTokens().allObjects,@"adTokens":NMAdTokens().allObjects,@"marketingTokens":NMMarketingTokens().allObjects,@"guideTokens":NMGuideTokens().allObjects};}
