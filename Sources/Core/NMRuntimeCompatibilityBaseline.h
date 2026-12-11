#import <Foundation/Foundation.h>
@interface NMRuntimeCompatibilityBaseline : NSObject
@property(nonatomic,copy,readonly) NSString *fingerprint;
@property(nonatomic,copy,readonly) NSDictionary *snapshot;
@property(nonatomic,copy,readonly) NSDate *capturedAt;
- (NSDictionary *)dictionaryRepresentation;
@end
FOUNDATION_EXPORT void NMCaptureCurrentRuntimeBaseline(void);
FOUNDATION_EXPORT NSDictionary *NMRuntimeCompatibilityBaselineSnapshot(void);
FOUNDATION_EXPORT BOOL NMCurrentRuntimeMatchesBaseline(void);
