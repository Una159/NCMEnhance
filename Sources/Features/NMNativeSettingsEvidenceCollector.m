#import "NMNativeSettingsEvidenceCollector.h"
#import "NMNativeSettingsBridgeEvidence.h"
#import "../Core/NMSettingsModelConstructionContract.h"
#import "../Core/NMSettingsSectionContract.h"
#import "../Core/NMSettingsSectionObjectShape.h"
#import "../Core/NMRuntimeFingerprint.h"
#import "../Core/NMEventStore.h"
#import <objc/runtime.h>
@interface NMNativeSettingsEvidenceCollector() @property(nonatomic,copy)NSDictionary *lastSnapshot;@end
@implementation NMNativeSettingsEvidenceCollector
+ (instancetype)sharedCollector{static id x;static dispatch_once_t once;dispatch_once(&once,^{x=[self new];});return x;}
- (NSArray *)liveModelEvidenceForHost:(UIViewController *)host{
 NSMutableArray *items=[NSMutableArray array];NSArray *names=@[@"SettingArrowCellModel",@"SettingArrowCellModelStruct",@"SettingCellModel"];
 for(NSString *name in names){Class cls=NSClassFromString(name);if(!cls)continue;NMSettingsModelConstructionContract *contract=NMResolveSettingsModelConstructionContract(NSStringFromClass(cls));[items addObject:[contract dictionaryRepresentation]];NMRecordSettingsBridgeEvidence(@"device.model.contract",NSStringFromClass(cls),@"",@"",@{@"contract":[contract dictionaryRepresentation]});}
 return items;
}
- (NSArray *)sectionEvidenceForHost:(UIViewController *)host{
 NMSettingsSectionContract *contract=NMResolveSettingsSectionContract();NSMutableArray *items=[NSMutableArray array];
 for(NMSettingsSectionMethod *method in contract.methods){if(!method.mutationCandidate)continue;NMSettingsSectionObjectShape *shape=NMResolveSettingsSectionObjectShape(method.ownerClass,method.selector);BOOL hostMatches=[host isKindOfClass:NSClassFromString(method.ownerClass)];NSDictionary *record=@{@"ownerClass":method.ownerClass?:@"",@"selector":method.selector?:@"",@"hostMatches":@(hostMatches),@"shape":[shape dictionaryRepresentation]};[items addObject:record];NMRecordSettingsBridgeEvidence(@"device.section.shape",method.ownerClass,method.selector,method.typeEncoding,record);}
 return items;
}
- (void)observeSettingsHost:(UIViewController *)host{
 if(!host||!NSThread.isMainThread)return;NSDictionary *snapshot=@{@"fingerprint":NMRuntimeFingerprintIdentifier()?:@"",@"hostClass":NSStringFromClass(host.class)?:@"",@"models":[self liveModelEvidenceForHost:host],@"sections":[self sectionEvidenceForHost:host],@"timestamp":@([NSDate date].timeIntervalSince1970)};self.lastSnapshot=snapshot;NMEventRecord(NMEventLevelInfo,@"settings.evidence",@"native settings device evidence captured",snapshot);
}
- (NSDictionary *)snapshot{return self.lastSnapshot?:@{@"available":@NO};}
@end
