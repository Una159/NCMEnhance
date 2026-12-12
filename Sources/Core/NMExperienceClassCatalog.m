#import "NMExperienceClassCatalog.h"
#import <objc/runtime.h>
#include <stdlib.h>
NSDictionary *NMExperienceClassCoverageSnapshot(void) {
    NSArray<NSString *> *tokens=@[@"SplashAd",@"FeedReward",@"RewardAd",@"StarPop",@"GuidePopup",@"PurchasedGuide",@"SidebarGuide",@"AvatarFrameGuide"];
    NSMutableDictionary *counts=[NSMutableDictionary dictionary]; NSMutableDictionary *samples=[NSMutableDictionary dictionary];
    int count=objc_getClassList(NULL,0); if(count<=0)return @{}; Class __unsafe_unretained *classes=(Class __unsafe_unretained *)calloc((size_t)count,sizeof(Class)); count=objc_getClassList(classes,count);
    for(int i=0;i<count;i++){NSString *name=NSStringFromClass(classes[i]); for(NSString *token in tokens){if(![name containsString:token])continue; counts[token]=@([counts[token] unsignedIntegerValue]+1); NSMutableArray *a=samples[token]?:[NSMutableArray array]; if(a.count<32)[a addObject:name]; samples[token]=a;}}
    free(classes); return @{@"counts":counts,@"samples":samples};
}
