#import "NMExperienceSuppressionStats.h"
static dispatch_queue_t NMStatsQueue(void){static dispatch_queue_t q;static dispatch_once_t once;dispatch_once(&once,^{q=dispatch_queue_create("com.una159.ncmenhance.experience-stats",DISPATCH_QUEUE_SERIAL);});return q;}
static NSMutableDictionary *NMStats(void){static NSMutableDictionary *d;static dispatch_once_t once;dispatch_once(&once,^{d=[NSMutableDictionary dictionary];});return d;}
void NMRecordExperienceSuppression(NSString *module,NSString *className){if(!module.length||!className.length)return;dispatch_async(NMStatsQueue(),^{NSMutableDictionary *m=NMStats();NSMutableDictionary *bucket=[m[module] mutableCopy]?:[NSMutableDictionary dictionary];bucket[className]=@([bucket[className] unsignedIntegerValue]+1);m[module]=bucket;});}
NSDictionary *NMExperienceSuppressionStatistics(void){__block NSDictionary *r;dispatch_sync(NMStatsQueue(),^{r=[NMStats() copy];});return r?:@{};}
void NMClearExperienceSuppressionStatistics(void){dispatch_async(NMStatsQueue(),^{[NMStats() removeAllObjects];});}
