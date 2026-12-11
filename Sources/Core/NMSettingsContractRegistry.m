#import "NMSettingsContractRegistry.h"
static dispatch_queue_t NMRegistryQueue(void){static dispatch_queue_t q;static dispatch_once_t once;dispatch_once(&once,^{q=dispatch_queue_create("com.una159.ncmenhance.contract-registry",DISPATCH_QUEUE_SERIAL);});return q;}
static NSMutableDictionary *NMRegistry(void){static NSMutableDictionary *d;static dispatch_once_t once;dispatch_once(&once,^{d=[NSMutableDictionary dictionary];});return d;}
@interface NMSettingsContractProfile ()
@property(nonatomic,copy,readwrite) NSString *fingerprint; @property(nonatomic,copy,readwrite) NSString *appVersion;
@property(nonatomic,copy,readwrite) NSString *buildVersion; @property(nonatomic,copy,readwrite) NSString *initializerSelector;
@property(nonatomic,copy,readwrite) NSString *cellClass; @property(nonatomic,copy,readwrite) NSString *modelClass;
@property(nonatomic,copy,readwrite) NSString *sectionMutationSelector; @property(nonatomic,assign,readwrite) BOOL verified;
@property(nonatomic,copy,readwrite) NSDate *verifiedAt;
@end
@implementation NMSettingsContractProfile
- (NSDictionary *)dictionaryRepresentation{return @{@"fingerprint":self.fingerprint?:@"",@"appVersion":self.appVersion?:@"",@"buildVersion":self.buildVersion?:@"",@"initializerSelector":self.initializerSelector?:@"",@"cellClass":self.cellClass?:@"",@"modelClass":self.modelClass?:@"",@"sectionMutationSelector":self.sectionMutationSelector?:@"",@"verified":@(self.verified),@"verifiedAt":@([self.verifiedAt timeIntervalSince1970])};}
@end
void NMRegisterVerifiedSettingsContract(NMRuntimeFingerprint *fp,NSString *initializer,NSString *cellClass,NSString *modelClass,NSString *sectionMutationSelector){
 if(!fp.identifier.length||!initializer.length||!cellClass.length||!modelClass.length||!sectionMutationSelector.length)return;
 NMSettingsContractProfile *p=[NMSettingsContractProfile new];p.fingerprint=fp.identifier;p.appVersion=fp.appVersion;p.buildVersion=fp.buildVersion;p.initializerSelector=initializer;p.cellClass=cellClass;p.modelClass=modelClass;p.sectionMutationSelector=sectionMutationSelector;p.verified=YES;p.verifiedAt=[NSDate date];
 dispatch_async(NMRegistryQueue(),^{NMRegistry()[p.fingerprint]=p;});
}
NMSettingsContractProfile *NMSettingsContractProfileForCurrentRuntime(void){NSString *key=NMRuntimeFingerprintIdentifier();if(!key.length)return nil;__block id p;dispatch_sync(NMRegistryQueue(),^{p=NMRegistry()[key];});return p;}
NSDictionary *NMSettingsContractRegistrySnapshot(void){__block NSDictionary *r;dispatch_sync(NMRegistryQueue(),^{NSMutableDictionary *m=[NSMutableDictionary dictionary];[NMRegistry() enumerateKeysAndObjectsUsingBlock:^(NSString *k,NMSettingsContractProfile *p,BOOL *stop){m[k]=[p dictionaryRepresentation];}];r=[m copy];});return r?:@{};}
void NMClearSettingsContractRegistry(void){dispatch_async(NMRegistryQueue(),^{[NMRegistry() removeAllObjects];});}
