#import "NMInterfaceHierarchyObserver.h"
#import "../Core/NMPreferences.h"
#import "../Core/NMEventStore.h"
#import <objc/runtime.h>
static const void *NMHierarchyObservedKey=&NMHierarchyObservedKey;
static dispatch_queue_t q;static NSMutableDictionary *counts;static NSMutableOrderedSet *samples;
static void NMEnsure(void){static dispatch_once_t once;dispatch_once(&once,^{q=dispatch_queue_create("com.una159.ncmenhance.interface-observer",DISPATCH_QUEUE_SERIAL);counts=[NSMutableDictionary dictionary];samples=[NSMutableOrderedSet orderedSet];});}
void NMInterfaceHierarchyObserveView(UIView *view){if(!view||!view.window||!NMPreferenceBool(NMPreferenceInterfaceHierarchyObserver,YES)||objc_getAssociatedObject(view,NMHierarchyObservedKey))return;NSString *name=NSStringFromClass(view.class);NSString *lower=name.lowercaseString;if(!([lower containsString:@"tab"]||[lower containsString:@"navigation"]||[lower containsString:@"search"]||[lower containsString:@"player"]||[lower containsString:@"playbar"]))return;objc_setAssociatedObject(view,NMHierarchyObservedKey,@YES,OBJC_ASSOCIATION_RETAIN_NONATOMIC);NMEnsure();dispatch_async(q,^{counts[name]=@([counts[name] unsignedIntegerValue]+1);if(samples.count<120)[samples addObject:name];});}
NSDictionary *NMInterfaceHierarchySnapshot(void){NMEnsure();__block NSDictionary *d;dispatch_sync(q,^{d=@{@"counts":[counts copy],@"samples":samples.array?:@[]};});return d;}
