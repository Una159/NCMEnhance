#import "NMRuntimeCompatibilityBaseline.h"
#import "NMRuntimeFingerprint.h"
#import "NMSettingsContractValidator.h"
#import "NMSettingsModelResolver.h"
#import "NMSettingsSectionContract.h"
static NMRuntimeCompatibilityBaseline *gBaseline; static dispatch_queue_t NMBaselineQueue(void){static dispatch_queue_t q;static dispatch_once_t once;dispatch_once(&once,^{q=dispatch_queue_create("com.una159.ncmenhance.runtime-baseline",DISPATCH_QUEUE_SERIAL);});return q;}
@interface NMRuntimeCompatibilityBaseline () @property(nonatomic,copy,readwrite) NSString *fingerprint; @property(nonatomic,copy,readwrite) NSDictionary *snapshot; @property(nonatomic,copy,readwrite) NSDate *capturedAt; @end
@implementation NMRuntimeCompatibilityBaseline
- (NSDictionary *)dictionaryRepresentation{return @{@"fingerprint":self.fingerprint?:@"",@"capturedAt":@([self.capturedAt timeIntervalSince1970]),@"snapshot":self.snapshot?:@{}};}
@end
void NMCaptureCurrentRuntimeBaseline(void){NMRuntimeFingerprint *fp=NMCaptureRuntimeFingerprint();NMRuntimeCompatibilityBaseline *b=[NMRuntimeCompatibilityBaseline new];b.fingerprint=fp.identifier;b.capturedAt=[NSDate date];b.snapshot=@{@"fingerprint":[fp dictionaryRepresentation],@"contracts":NMSettingsContractValidationSnapshot()?:@{},@"models":NMSettingsModelResolutionSnapshot()?:@{},@"sections":NMSettingsSectionContractSnapshot()?:@{}};dispatch_async(NMBaselineQueue(),^{gBaseline=b;});}
NSDictionary *NMRuntimeCompatibilityBaselineSnapshot(void){__block id b;dispatch_sync(NMBaselineQueue(),^{b=gBaseline;});return b?[b dictionaryRepresentation]:@{@"available":@NO};}
BOOL NMCurrentRuntimeMatchesBaseline(void){__block NSString *key;dispatch_sync(NMBaselineQueue(),^{key=gBaseline.fingerprint;});return key.length&&[key isEqualToString:NMRuntimeFingerprintIdentifier()];}
