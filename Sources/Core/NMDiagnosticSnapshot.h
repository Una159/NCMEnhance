#import <Foundation/Foundation.h>
#import "NMDiagnostics.h"

@interface NMDiagnosticSnapshot : NSObject
@property(nonatomic,copy,readonly) NSString *bundleIdentifier;
@property(nonatomic,copy,readonly) NSString *appVersion;
@property(nonatomic,copy,readonly) NSString *buildVersion;
@property(nonatomic,copy,readonly) NSString *systemVersion;
@property(nonatomic,copy,readonly) NSString *deviceModel;
@property(nonatomic,copy,readonly) NSDate *capturedAt;
@property(nonatomic,copy,readonly) NSDictionary<NSString *,NSString *> *classStates;
@property(nonatomic,copy,readonly) NSDictionary<NSString *,NSNumber *> *featureStates;
@property(nonatomic,copy,readonly) NSArray<NSDictionary *> *settingsPageMetrics;
@property(nonatomic,copy,readonly) NSDictionary *visualSnapshot;
+ (instancetype)capture;
- (NSDictionary *)dictionaryRepresentation;
- (NSString *)textReport;
- (NSData *)JSONData:(NSError **)error;
@end

FOUNDATION_EXPORT NSString *NMDiagnosticWriteSnapshot(NMDiagnosticSnapshot *snapshot, NSError **error);
FOUNDATION_EXPORT NSString *NMDiagnosticWriteCombinedReport(NMDiagnosticSnapshot *snapshot, NSError **error);
