#import "NMNativeSettingsVerificationReport.h"
#import "NMBuildIdentity.h"
#import "NMDeviceContractVerification.h"
#import "NMSettingsContractCandidate.h"
#import "NMRuntimeFingerprint.h"
#import "../Features/NMNativeSettingsEvidenceCollector.h"
#import "../Features/NMNativeSettingsBridgeEvidence.h"
NSDictionary *NMNativeSettingsMinimalVerificationReport(void){NSMutableArray *recent=[NSMutableArray array];for(NMNativeSettingsBridgeEvidence *e in NMSettingsBridgeEvidenceRecent(80))[recent addObject:[e dictionaryRepresentation]];return @{@"schema":@1,@"plugin":@{@"commit": NM_BUILD_COMMIT, @"build": NM_BUILD_NUMBER},@"generatedAt":@([NSDate date].timeIntervalSince1970),@"fingerprint":[NMCaptureRuntimeFingerprint() dictionaryRepresentation]?:@{},@"verification":NMDeviceContractVerificationSnapshot()?:@{},@"candidate":[NMBuildSettingsContractCandidate() dictionaryRepresentation]?:@{},@"deviceEvidence":[[NMNativeSettingsEvidenceCollector sharedCollector] snapshot]?:@{},@"recentBridgeEvidence":recent};}
NSString *NMWriteNativeSettingsMinimalVerificationReport(NSError **error){NSData *data=[NSJSONSerialization dataWithJSONObject:NMNativeSettingsMinimalVerificationReport() options:NSJSONWritingPrettyPrinted error:error];if(!data)return nil;NSString *dir=[NSTemporaryDirectory() stringByAppendingPathComponent:@"NCMEnhance"];[[NSFileManager defaultManager] createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:nil];NSString *path=[dir stringByAppendingPathComponent:@"native-settings-verification.json"];return [data writeToFile:path options:NSDataWritingAtomic error:error]?path:nil;}
