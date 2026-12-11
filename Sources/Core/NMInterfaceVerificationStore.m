#import "NMInterfaceVerificationStore.h"
#import "NMEventStore.h"
static NSString * const NMInterfaceVerificationDefaultsKey=@"NCMEnhance.InterfaceVerification.v1";
static NSString *NMKey(NSString *c,NSString *r){return [NSString stringWithFormat:@"%@|%@",r?:@"unknown",c?:@"unknown"];}
static NSMutableDictionary *NMLoad(void){NSDictionary *d=[NSUserDefaults.standardUserDefaults dictionaryForKey:NMInterfaceVerificationDefaultsKey];return d?[d mutableCopy]:[NSMutableDictionary dictionary];}
void NMInterfaceVerificationRecord(NSString *className,NSString *role,BOOL approved,NSString *evidence){if(!className.length||!role.length)return;NSMutableDictionary *d=NMLoad();d[NMKey(className,role)]=@{@"class":className,@"role":role,@"approved":@(approved),@"evidence":evidence?:@"",@"updatedAt":@([[NSDate date] timeIntervalSince1970])};[NSUserDefaults.standardUserDefaults setObject:d forKey:NMInterfaceVerificationDefaultsKey];NMEventRecord(NMEventLevelInfo,@"interface.verification",approved?@"component approved":@"component rejected",@{@"class":className,@"role":role});}
BOOL NMInterfaceVerificationIsApproved(NSString *className,NSString *role){NSDictionary *x=NMLoad()[NMKey(className,role)];return [x[@"approved"] boolValue];}
NSDictionary *NMInterfaceVerificationSnapshot(void){return [NMLoad() copy];}
