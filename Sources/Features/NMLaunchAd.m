#import "NMLaunchAd.h"
#import "../Core/NMDiagnostics.h"
#import <objc/runtime.h>
#import <objc/message.h>
#include <string.h>
static char kState;
static BOOL Match(Class c,SEL s,const char*r,unsigned int n){Method m=class_getInstanceMethod(c,s);if(!m||method_getNumberOfArguments(m)!=n)return NO;char t[32]={0};method_getReturnType(m,t,sizeof(t));return strcmp(t,r)==0;}
static BOOL Enabled(void){NSNumber*v=[NSUserDefaults.standardUserDefaults objectForKey:@"UNA.AutoSkipLaunchAd"];return !v||v.boolValue;}
static BOOL Visible(UIControl*b){if(!b||!b.enabled||!b.window||CGRectIsEmpty(b.bounds))return NO;for(UIView*v=b;v;v=v.superview)if(v.hidden||v.alpha<.01||!v.userInteractionEnabled)return NO;return YES;}
static void Try(UIView*v,NSUInteger r){if(!NSThread.isMainThread||!Enabled()||!v.window||[objc_getAssociatedObject(v,&kState)isEqual:@2])return;Class c=object_getClass(v);SEL bs=NSSelectorFromString(@"topRightSkipBtn"),ds=NSSelectorFromString(@"delegate"),ss=NSSelectorFromString(@"skipAction");id(*get)(id,SEL)=(id(*)(id,SEL))objc_msgSend;id b=Match(c,bs,"@",2)?get(v,bs):nil,d=Match(c,ds,"@",2)?get(v,ds):nil;if(Match(c,ss,"v",2)&&[b isKindOfClass:UIControl.class]&&Visible(b)&&d){objc_setAssociatedObject(v,&kState,@2,OBJC_ASSOCIATION_RETAIN_NONATOMIC);((void(*)(id,SEL))objc_msgSend)(v,ss);NMDiagnosticLog(@"launch skip invoked %@ retry=%lu",NSStringFromClass(c),(unsigned long)r);return;}if(r<6){__weak UIView*w=v;dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(.025*NSEC_PER_SEC)),dispatch_get_main_queue(),^{if(w)Try(w,r+1);});}}
BOOL NMLaunchAdCanInstall(void){Class c=NSClassFromString(@"NMLaunchAdSubBaseView");return c&&[c isSubclassOfClass:UIView.class]&&Match(c,@selector(layoutSubviews),"v",2)&&Match(c,NSSelectorFromString(@"skipAction"),"v",2)&&Match(c,NSSelectorFromString(@"topRightSkipBtn"),"@",2)&&Match(c,NSSelectorFromString(@"delegate"),"@",2);}
void NMLaunchAdHandleView(UIView*v){Try(v,0);}
