#import <Foundation/Foundation.h>

@interface NMNativeSettingsBridgeEvidence : NSObject
@property(nonatomic,copy,readonly) NSDate *timestamp;
@property(nonatomic,copy,readonly) NSString *category;
@property(nonatomic,copy,readonly) NSString *runtimeClass;
@property(nonatomic,copy,readonly) NSString *selector;
@property(nonatomic,copy,readonly) NSString *typeEncoding;
@property(nonatomic,copy,readonly) NSDictionary *metadata;
- (NSDictionary *)dictionaryRepresentation;
@end

FOUNDATION_EXPORT void NMRecordSettingsBridgeEvidence(NSString *category,
                                                       NSString *runtimeClass,
                                                       NSString *selector,
                                                       NSString *typeEncoding,
                                                       NSDictionary *metadata);
FOUNDATION_EXPORT NSArray<NMNativeSettingsBridgeEvidence *> *NMSettingsBridgeEvidenceRecent(NSUInteger limit);
FOUNDATION_EXPORT NSDictionary *NMSettingsBridgeEvidenceSummary(void);
FOUNDATION_EXPORT void NMSettingsBridgeEvidenceClear(void);
